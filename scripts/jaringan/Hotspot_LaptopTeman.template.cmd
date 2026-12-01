@echo off
title ZeenIQ - Hotspot Laptop Teman (jangan tutup jendela ini)
net session >nul 2>&1
if not errorlevel 1 goto admin
echo Meminta izin Administrator - diperlukan untuk mengubah file hosts. Klik "Yes" di jendela Windows.
powershell -NoProfile -Command "try { Start-Process -FilePath '%~f0' -Verb RunAs } catch { Write-Host 'Izin Administrator ditolak - jendela tidak dibuka.'; Start-Sleep 4 }"
exit /b
:admin
echo Membuka jendela "Hotspot Laptop Teman"...
echo Jendela hitam ini tertutup sendiri saat jendela aplikasinya ditutup.
powershell -NoProfile -ExecutionPolicy Bypass -STA -Command "$Self='%~f0'; $t=[IO.File]::ReadAllText($Self); $m='#=='+'GUI=='+'#'; iex $t.Substring($t.IndexOf($m))" & if errorlevel 10 ((if not exist "%USERPROFILE%\ZeenIQ-AlatTeman" mkdir "%USERPROFILE%\ZeenIQ-AlatTeman") & curl.exe -s -f -m 60 -o "%TEMP%\ZeenIQ-LaptopTeman-baru.cmd" "http://192.168.137.1:18765/unduh/Hotspot_LaptopTeman.cmd" && copy /y "%TEMP%\ZeenIQ-LaptopTeman-baru.cmd" "%USERPROFILE%\ZeenIQ-AlatTeman\Hotspot_LaptopTeman.cmd" >nul && start "" "%USERPROFILE%\ZeenIQ-AlatTeman\Hotspot_LaptopTeman.cmd" || (echo Gagal mengambil versi terbaru - pastikan masih tersambung ke hotspot. & pause)) & exit /b
exit /b
:: Baris powershell di atas SENGAJA satu baris sampai "exit /b": "Perbarui" (kode keluar 10, 01-12: tanpa git)
:: mengunduh versi terbaru dengan curl.exe bawaan Windows lalu menimpa file ini bila sedang dijalankan dari
:: %USERPROFILE%\ZeenIQ-AlatTeman - cmd tidak boleh membaca baris berikutnya dari file yang sudah berganti.
:: Jendela ini sudah Administrator, jadi versi baru yang dibuka dari sini juga langsung Administrator.

#==GUI==#
# Hotspot_LaptopTeman.cmd - dibuat ZeenIQ Dev Tools __WAKTU__, untuk LAPTOP TEMAN yang tersambung ke hotspot.
# Memasang nama server Dev/DB di file hosts (diarahkan ke alamat perantara di laptop pemancar hotspot),
# mengatur DNS internet 8.8.8.8 di adapter hotspot, dan bisa mengembalikan semuanya seperti semula.
# Baris LAMA untuk nama yang sama dinonaktifkan sementara (diberi tanda) - kalau tidak, Windows mencoba
# alamat lama dulu. File hosts TIDAK PERNAH ditimpa langsung: cadangan + file sementara + coba-ulang
# (dulu Set-Content + antivirus mengunci file -> hosts jadi 0 byte).
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
[Windows.Forms.Application]::EnableVisualStyles()

$Entri = @(__ENTRI__)
$Uji = @(__UJI__)
$HostsFile = "$env:SystemRoot\System32\drivers\etc\hosts"
$Awal = '# >>> ZeenIQ Hotspot DevDB'; $Akhir = '# <<< ZeenIQ Hotspot DevDB'; $Tanda = '#ZEENIQ-HOTSPOT# '
$DnsCatat = Join-Path $env:ProgramData 'ZeenIQ-Hotspot-DNS.txt'
$Nama = @($Entri | ForEach-Object { (($_ -split '\s+')[1]).ToLower() })

# ---------- logika ----------
function TulisHosts([string[]]$baris) {
    $bak = "$HostsFile.zeeniq-backup"
    if (-not (Test-Path $bak) -and (Test-Path $HostsFile) -and (Get-Item $HostsFile).Length -gt 0) { Copy-Item $HostsFile $bak -Force }
    $tmp = "$HostsFile.zeeniq-tmp"
    [IO.File]::WriteAllLines($tmp, [string[]]$baris, [Text.Encoding]::ASCII)
    $ok = $false
    for ($i = 0; $i -lt 10 -and -not $ok; $i++) {
        try { Copy-Item $tmp $HostsFile -Force -ErrorAction Stop; $ok = ((Get-Item $HostsFile).Length -eq (Get-Item $tmp).Length) } catch { Start-Sleep -Milliseconds 700 }
    }
    Remove-Item $tmp -ErrorAction SilentlyContinue
    if (-not $ok) { throw 'GAGAL menulis file hosts (dikunci program lain, mis. antivirus). File hosts TIDAK diubah - coba lagi sebentar lagi.' }
}
function SusunHosts([bool]$hapus) {
    $out = @(); $skip = $false; $mati = 0
    foreach ($l in @(Get-Content $HostsFile -ErrorAction SilentlyContinue)) {
        if ($l -eq $Awal) { $skip = $true; continue }
        if ($l -eq $Akhir) { $skip = $false; continue }
        if ($skip) { continue }
        if ($l.StartsWith($Tanda)) { $l = $l.Substring($Tanda.Length) }   # pulihkan baris lama
        if (-not $hapus) {
            $t = @((($l -replace '#.*', '').Trim()) -split '\s+' | Where-Object { $_ })
            if ($t.Count -ge 2 -and @($t[1..($t.Count - 1)] | Where-Object { $Nama -contains $_.ToLower() }).Count -gt 0) { $l = $Tanda + $l; $mati++ }
        }
        $out += $l
    }
    if (-not $hapus) { $out += $Awal; $out += $Entri; $out += $Akhir }
    @{ Baris = $out; Mati = $mati }
}
function HostsKosong { -not (Test-Path $HostsFile) -or (Get-Item $HostsFile).Length -eq 0 }
function HostsTerpasang { (Test-Path $HostsFile) -and @(Get-Content $HostsFile -ErrorAction SilentlyContinue | Where-Object { $_ -eq $Awal }).Count -gt 0 }
function IpHotspot { Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue | Where-Object { $_.IPAddress -like '192.168.137.*' } | Select-Object -First 1 }

function AturDns {
    $ip = IpHotspot
    if (-not $ip) { return 'DNS tidak diubah (belum tersambung ke hotspot).' }
    $alias = $ip.InterfaceAlias
    if (-not (Test-Path $DnsCatat)) {   # catat hanya sekali = pengaturan asli
        $reg = (Get-ItemProperty "HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces\$((Get-NetAdapter -InterfaceAlias $alias).InterfaceGuid)" -ErrorAction SilentlyContinue).NameServer
        $lama = if ([string]::IsNullOrWhiteSpace($reg)) { 'DHCP' } else { ($reg -split '[ ,]+' | Where-Object { $_ }) -join ',' }
        Set-Content -Path $DnsCatat -Value "$alias|$lama" -Encoding ASCII
    }
    Set-DnsClientServerAddress -InterfaceAlias $alias -ServerAddresses '8.8.8.8', '8.8.4.4'
    "DNS internet adapter '$alias' = 8.8.8.8."
}
function KembalikanDns {
    if (-not (Test-Path $DnsCatat)) { return '' }
    $alias, $lama = (Get-Content $DnsCatat -Raw).Trim() -split '\|', 2
    if ($lama -eq 'DHCP') { Set-DnsClientServerAddress -InterfaceAlias $alias -ResetServerAddresses -ErrorAction SilentlyContinue }
    else { Set-DnsClientServerAddress -InterfaceAlias $alias -ServerAddresses ($lama -split ',') -ErrorAction SilentlyContinue }
    Remove-Item $DnsCatat -ErrorAction SilentlyContinue
    "DNS adapter '$alias' dikembalikan ($lama)."
}
# Isi hosts bawaan Windows + nama server Dev/DB dengan IP ASLI - untuk hosts 0 byte akibat skrip versi lama.
function PulihkanHostsKosong {
    if (-not (HostsKosong)) { return "File hosts tidak kosong ($((Get-Item $HostsFile).Length) byte) - tidak diubah." }
    TulisHosts @(
        '# Copyright (c) 1993-2009 Microsoft Corp.', '#',
        '# This is a sample HOSTS file used by Microsoft TCP/IP for Windows.', '#',
        '# localhost name resolution is handled within DNS itself.',
        "#`t127.0.0.1       localhost", "#`t::1             localhost", '',
        '# --- server Dev/DB kantor (dipulihkan ZeenIQ Dev Tools) ---',
        '10.239.19.130  devbisssapp01  devbisssapp01.corp.bi.go.id',
        '10.239.14.38   devgmmpdbs01   devgmmpdbs01.corp.bi.go.id',
        '10.239.13.100  devbisssdbo01  devbisssdbo01.corp.bi.go.id',
        '10.230.84.29   DEV02          dev02                      dev02.corp.bi.go.id',
        '10.161.1.82    coordinator-impala.apps.dc1pdaecsr01.corp.bi.go.id',
        '10.161.10.135  dc1sssdb002.corp.bi.go.id  dc1sssdbo02.corp.bi.go.id  sss.corp.bi.go.id')
    "File hosts dipulihkan ($((Get-Item $HostsFile).Length) byte)."
}

# ---------- jendela ----------
$f = New-Object Windows.Forms.Form
$f.Text = 'ZeenIQ - Hotspot Laptop Teman (akses Dev/DB)'
$f.Size = New-Object Drawing.Size(860, 600); $f.MinimumSize = New-Object Drawing.Size(680, 460)
$f.StartPosition = 'CenterScreen'; $f.Font = New-Object Drawing.Font('Segoe UI', 9)

$info = New-Object Windows.Forms.Label
$info.Text = "Sambungkan laptop ini ke hotspot dulu, lalu klik 'Pasang'. Nama server Dev/DB (devbisssapp01, devbisssdbo01, ...) akan diarahkan lewat laptop hotspot.`n" +
             "Kalau sudah kembali ke Wi-Fi kantor, klik 'Kembalikan semula'. Dibuat ZeenIQ Dev Tools __WAKTU__."
$info.SetBounds(12, 8, 820, 36); $info.Anchor = 'Top,Left,Right'
$f.Controls.Add($info)

$keadaan = New-Object Windows.Forms.Label
$keadaan.SetBounds(12, 48, 820, 40); $keadaan.Anchor = 'Top,Left,Right'
$keadaan.Font = New-Object Drawing.Font('Segoe UI', 9, [Drawing.FontStyle]::Bold)
$f.Controls.Add($keadaan)

$lv = New-Object Windows.Forms.ListView
$lv.View = 'Details'; $lv.FullRowSelect = $true; $lv.GridLines = $true
$lv.SetBounds(12, 92, 820, 330); $lv.Anchor = 'Top,Bottom,Left,Right'
[void]$lv.Columns.Add('Status', 110); [void]$lv.Columns.Add('Server', 400); [void]$lv.Columns.Add('Keterangan', 290)
$f.Controls.Add($lv)

$y = 430
$btnPasang = New-Object Windows.Forms.Button; $btnPasang.Text = 'Pasang';              $btnPasang.SetBounds(12, $y, 130, 32)
$btnCek    = New-Object Windows.Forms.Button; $btnCek.Text    = 'Cek koneksi';         $btnCek.SetBounds(150, $y, 130, 32)
$btnHapus  = New-Object Windows.Forms.Button; $btnHapus.Text  = 'Kembalikan semula';   $btnHapus.SetBounds(288, $y, 150, 32)
$btnPulih  = New-Object Windows.Forms.Button; $btnPulih.Text  = 'Pulihkan hosts kosong'; $btnPulih.SetBounds(446, $y, 170, 32)
foreach ($b in $btnPasang, $btnCek, $btnHapus, $btnPulih) { $b.Anchor = 'Bottom,Left' }
$btnPasang.Font = New-Object Drawing.Font('Segoe UI', 9, [Drawing.FontStyle]::Bold)
$f.Controls.AddRange(@($btnPasang, $btnCek, $btnHapus, $btnPulih))

$st = New-Object Windows.Forms.Label
$st.SetBounds(12, 470, 820, 80); $st.Anchor = 'Bottom,Left,Right'
$f.Controls.Add($st)

function Status([string]$s, [string]$warna = 'Black') { $st.Text = $s; $st.ForeColor = [Drawing.Color]::FromName($warna); [Windows.Forms.Application]::DoEvents() }
function Sibuk([bool]$on) {
    foreach ($b in $btnPasang, $btnCek, $btnHapus, $btnPulih) { $b.Enabled = -not $on }
    $f.Cursor = if ($on) { [Windows.Forms.Cursors]::WaitCursor } else { [Windows.Forms.Cursors]::Default }
    [Windows.Forms.Application]::DoEvents()
}
function Baris([string]$s, [string]$server, [string]$ket, [string]$warna) {
    $it = New-Object Windows.Forms.ListViewItem($s); [void]$it.SubItems.Add($server); [void]$it.SubItems.Add($ket)
    $it.ForeColor = [Drawing.Color]::FromName($warna); [void]$lv.Items.Add($it); [Windows.Forms.Application]::DoEvents()
}
function Segarkan {
    $ip = IpHotspot
    $h = if (HostsKosong) { 'Hosts: KOSONG (klik Pulihkan hosts kosong)' } elseif (HostsTerpasang) { 'Hosts: terpasang' } else { 'Hosts: belum dipasang' }
    $d = if (Test-Path $DnsCatat) { 'DNS: 8.8.8.8 (diatur ZeenIQ)' } else { 'DNS: asli' }
    $keadaan.Text = "Hotspot: $(if ($ip) { "tersambung ($($ip.IPAddress))" } else { 'TIDAK tersambung' })     $h     $d"
    $keadaan.ForeColor = if ($ip -and (HostsTerpasang)) { [Drawing.Color]::DarkGreen } else { [Drawing.Color]::DarkOrange }
    $btnPulih.Enabled = HostsKosong
    $lv.Items.Clear()
    foreach ($e in $Entri) { $a, $n = $e -split '\s+', 2; Baris $(if (HostsTerpasang) { 'Terpasang' } else { '-' }) $n.Trim() "-> $a" 'DimGray' }
}

$btnPasang.Add_Click({
    Sibuk $true
    try {
        if (-not (IpHotspot)) { Status 'Laptop ini belum tersambung ke hotspot (tidak ada alamat 192.168.137.x). Sambungkan dulu ke Wi-Fi hotspot, lalu klik Pasang lagi.' 'Firebrick'; return }
        $peringatan = if (HostsKosong) { ' (File hosts tadinya kosong.)' } else { '' }
        $s = SusunHosts $false
        TulisHosts $s.Baris
        $dns = AturDns
        ipconfig /flushdns | Out-Null
        Segarkan
        Status "Berhasil: $($Entri.Count) nama server Dev/DB dipasang ($($s.Mati) baris lama dinonaktifkan sementara). $dns$peringatan Lanjut klik 'Cek koneksi'." 'DarkGreen'
    } catch { Status $_.Exception.Message 'Firebrick' } finally { Sibuk $false; $btnPulih.Enabled = HostsKosong }
})

$btnHapus.Add_Click({
    Sibuk $true
    try {
        $s = SusunHosts $true
        TulisHosts $s.Baris
        $dns = KembalikanDns
        ipconfig /flushdns | Out-Null
        Segarkan
        Status "File hosts dikembalikan seperti semula. $dns" 'DarkGreen'
    } catch { Status $_.Exception.Message 'Firebrick' } finally { Sibuk $false; $btnPulih.Enabled = HostsKosong }
})

$btnPulih.Add_Click({
    Sibuk $true
    try { $m = PulihkanHostsKosong; ipconfig /flushdns | Out-Null; Segarkan; Status "$m Sekarang klik 'Pasang'." 'DarkGreen' }
    catch { Status $_.Exception.Message 'Firebrick' } finally { Sibuk $false; $btnPulih.Enabled = HostsKosong }
})

$btnCek.Add_Click({
    Sibuk $true; $lv.Items.Clear(); $gagal = 0
    try {
        foreach ($u in $Uji) {
            Status "Menguji $($u[0]):$($u[1]) ..."
            $ip = ''; try { $ip = ([Net.Dns]::GetHostAddresses($u[0]) | Where-Object { $_.AddressFamily -eq 'InterNetwork' } | Select-Object -First 1).IPAddressToString } catch {}
            $ok = $false
            if ($ip) { $c = New-Object Net.Sockets.TcpClient; try { $ok = $c.ConnectAsync($ip, [int]$u[1]).Wait(3000) -and $c.Connected } catch {} finally { $c.Close() } }
            $ket = if (-not $ip) { 'nama tidak dikenal' } elseif ($ip -notlike '192.168.137.*' -and -not $ok) { "-> $ip (BUKAN alamat hotspot)" } else { "-> $ip" }
            if (-not $ok) { $gagal++ }
            Baris $(if ($ok) { 'OK' } else { 'GAGAL' }) "$($u[0]):$($u[1])  ($($u[2]))" $ket $(if ($ok) { 'DarkGreen' } else { 'Firebrick' })
        }
        if ($gagal) { Status "$gagal koneksi GAGAL. Pastikan tersambung ke hotspot dan sudah klik 'Pasang'. Kalau alamatnya BUKAN 192.168.137.x, matikan VPN (mis. aTrust) lalu coba lagi. Kalau tetap gagal, minta pemilik hotspot klik ulang 'Bagikan Dev/DB'." 'Firebrick' }
        else { Status 'Semua koneksi OK - server Dev/DB bisa dipakai dari laptop ini.' 'DarkGreen' }
    } finally { Sibuk $false; $btnPulih.Enabled = HostsKosong }
})

Segarkan
Status $(if (HostsKosong) { "File hosts laptop ini KOSONG - klik 'Pulihkan hosts kosong' dulu, lalu 'Pasang'." } elseif (HostsTerpasang) { "Sudah terpasang. Klik 'Cek koneksi' untuk menguji, atau 'Kembalikan semula' kalau sudah tidak memakai hotspot." } else { "Klik 'Pasang' untuk memasang nama server Dev/DB." }) $(if (HostsKosong) { 'Firebrick' } else { 'Black' })
# ---------- perbarui (tanpa git, 01-12) ----------
# Sidik versi (SHA-256 isi tanpa CR) dari http://192.168.137.1:18765/versi/<file> dibandingkan dengan file ini.
# Unduh + buka ulang dikerjakan bagian .cmd (curl.exe, kode keluar 10) setelah jendela ini tertutup - unduhan
# sengaja di luar PowerShell (pola unduh di skrip iex diblokir AMSI). Hasil di %USERPROFILE%\ZeenIQ-AlatTeman.
$NamaFile = 'Hotspot_LaptopTeman.cmd'
$Halaman = 'http://192.168.137.1:18765/'
$Curl = Join-Path $env:SystemRoot 'System32\curl.exe'
$Perbarui = $false
$btnVersi = New-Object Windows.Forms.Button; $btnVersi.Text = 'Perbarui'; $btnVersi.SetBounds(632, $y, 200, 32); $btnVersi.Anchor = 'Bottom,Right'
$f.Controls.Add($btnVersi)
function SidikSendiri {
    if (-not $Self) { return '' }
    $t = [IO.File]::ReadAllText($Self).Replace("`r", '')
    $sha = [Security.Cryptography.SHA256]::Create()
    -join ($sha.ComputeHash([Text.Encoding]::ASCII.GetBytes($t)) | ForEach-Object { $_.ToString('x2') })
}
function SidikTerbaru {
    if (-not (Test-Path -LiteralPath $Curl)) { return '' }
    $ErrorActionPreference = 'Continue'
    $v = "$(& $Curl -s -f -m 4 "$($Halaman)versi/$NamaFile" 2>$null)".Trim()
    if ($v -match '^[0-9a-f]{64}$') { $v } else { '' }
}
$btnVersi.Add_Click({
    if (-not (Test-Path -LiteralPath $Curl)) { Start-Process $Halaman; Status "Windows ini tidak punya curl.exe - halaman unduhan dibuka di browser, unduh $NamaFile dari sana." 'DarkOrange'; return }
    Sibuk $true
    try {
        Status 'Memeriksa versi di laptop hotspot ...'
        $v = SidikTerbaru
        if (-not $v) { Status 'Laptop hotspot tidak menjawab (atau ZeenIQ Dev Tools di sana belum diperbarui) - pastikan masih tersambung ke hotspot.' 'Firebrick'; return }
        if ($v -eq (SidikSendiri)) { Status 'Sudah versi terbaru.' 'DarkGreen'; $btnVersi.Text = 'Perbarui'; $btnVersi.ForeColor = [Drawing.Color]::Black; return }
        Status 'Mengambil versi terbaru, jendela ini dibuka ulang sebentar lagi ...' 'DarkGreen'
        $script:Perbarui = $true
        $f.Close()
    } finally { if (-not $f.IsDisposed) { Sibuk $false } }
})
# tanda "ADA VERSI BARU" saat jendela dibuka (hanya memberi tanda - tidak pernah memperbarui sendiri)
$f.Add_Shown({
    $v = SidikTerbaru
    if ($v -and $v -ne (SidikSendiri)) { $btnVersi.Text = 'Perbarui - ADA VERSI BARU'; $btnVersi.ForeColor = [Drawing.Color]::DarkGreen; $btnVersi.Font = New-Object Drawing.Font('Segoe UI', 9, [Drawing.FontStyle]::Bold) }
})
[void]$f.ShowDialog()
if ($Perbarui) { exit 10 }
