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
$PakaiPerantara = $false
# ---------- daftar server: bawaan + ubahan pengguna (01-12: ubah / tambah / hapus lewat klik kanan) ----------
# Ubahan disimpan per pengguna di %LOCALAPPDATA%\ZeenIQ-HotspotAdmin-Server.json sebagai SELISIH dari bawaan (Ubah / Hapus /
# Tambah) - server baru dari versi alat berikutnya tetap muncul, ubahan teman tidak hilang saat Perbarui.
$AturFile = Join-Path $env:LOCALAPPDATA 'ZeenIQ-HotspotAdmin-Server.json'
$EntriBawaan = @($Entri); $UjiBawaan = @($Uji)
function JenisDari([int]$p) { if ($p -in 1521, 1433, 3306, 5432) { 'db' } elseif ($p -in 3389, 22, 445) { 'lain' } else { 'web' } }
function NamaEntri([string]$e) { $a, $n = $e -split '\s+', 2; @{ Alamat = $a; Nama = @("$n".Trim() -split '\s+' | Where-Object { $_ }) } }
function Bawaan {
    @(foreach ($u in $UjiBawaan) {
        $al = if ($u.Count -ge 4 -and $u[3]) { "$($u[3])" } else { '' }
        if (-not $al) { foreach ($e in $EntriBawaan) { $x = NamaEntri $e; if ($x.Nama -contains $u[0]) { $al = $x.Alamat; break } } }
        $hs = @($u[0]); if ($al) { foreach ($e in $EntriBawaan) { $x = NamaEntri $e; if ($x.Alamat -eq $al) { $hs += @($x.Nama | Where-Object { $hs -cnotcontains $_ }) } } }
        [pscustomobject]@{ Label = "$($u[2])"; Nama = "$($u[0])"; Port = [int]$u[1]; Alamat = $al; Hosts = ($hs -join ' ')
                           Jenis = $(if ($u.Count -ge 5 -and $u[4]) { "$($u[4])" } else { JenisDari $u[1] }); Asal = 'bawaan' }
    })
}
function MuatDaftar {
    $d = @(Bawaan)
    if (Test-Path -LiteralPath $AturFile) {
        try {
            $a = [IO.File]::ReadAllText($AturFile) | ConvertFrom-Json
            foreach ($x in @($a.Ubah)) {
                if (-not $x) { continue }
                $r = $d | Where-Object Label -eq $x.Label | Select-Object -First 1
                if ($r) { $r.Hosts = "$($x.Hosts)"; $r.Nama = @("$($x.Hosts)" -split ' ')[0]; $r.Alamat = "$($x.Alamat)"; $r.Port = [int]$x.Port; $r.Jenis = "$($x.Jenis)"; $r.Asal = 'diubah' }
            }
            $hapus = @($a.Hapus | Where-Object { $_ })
            $d = @($d | Where-Object { $hapus -notcontains $_.Label })
            foreach ($x in @($a.Tambah)) {
                if (-not $x) { continue }
                $d += [pscustomobject]@{ Label = "$($x.Label)"; Nama = @("$($x.Hosts)" -split ' ')[0]; Port = [int]$x.Port; Alamat = "$($x.Alamat)"; Hosts = "$($x.Hosts)"; Jenis = "$($x.Jenis)"; Asal = 'tambahan' }
            }
        } catch {}
    }
    $d
}
function SimpanDaftar {
    $b = @(Bawaan); $ubah = @(); $tambah = @()
    foreach ($r in $script:Daftar) {
        $o = $b | Where-Object Label -eq $r.Label | Select-Object -First 1
        $rec = [ordered]@{ Label = $r.Label; Hosts = $r.Hosts; Alamat = $r.Alamat; Port = $r.Port; Jenis = $r.Jenis }
        if ($r.Asal -eq 'tambahan' -or -not $o) { $tambah += $rec }
        elseif ($o.Hosts -ne $r.Hosts -or $o.Alamat -ne $r.Alamat -or $o.Port -ne $r.Port -or $o.Jenis -ne $r.Jenis) { $ubah += $rec }
    }
    $ada = @($script:Daftar | ForEach-Object Label)
    $hapus = @($b | Where-Object { $ada -notcontains $_.Label } | ForEach-Object Label)
    if (-not ($ubah.Count + $tambah.Count + $hapus.Count)) { Remove-Item -LiteralPath $AturFile -ErrorAction SilentlyContinue; return }
    [IO.File]::WriteAllText($AturFile, ([ordered]@{ Ubah = $ubah; Hapus = $hapus; Tambah = $tambah } | ConvertTo-Json -Depth 4))
}
# daftar -> $Uji (nama, port, label, alamat, jenis) + $Entri (baris hosts "alamat  nama") + $Nama + $Rules
function TerapkanDaftar {
    $u = @(); foreach ($r in $script:Daftar) { $u += , @($r.Nama, $r.Port, $r.Label, $r.Alamat, $r.Jenis) }
    $script:Uji = $u
    $peta = New-Object Collections.Specialized.OrderedDictionary   # peka huruf besar-kecil (DEV02 dan dev02 = dua baris hosts, seperti bawaan)
    foreach ($r in $script:Daftar) { if ($r.Alamat) { foreach ($n in @($r.Hosts -split ' ' | Where-Object { $_ })) { if (-not $peta.Contains($n)) { $peta[$n] = "$($r.Alamat)  $n" } } } }
    # nama bawaan yang tidak milik server mana pun di daftar bawaan tetap dipasang seperti semula
    $milik = @(Bawaan | ForEach-Object { @($_.Hosts -split ' ') } | ForEach-Object { $_.ToLower() })
    foreach ($e in $EntriBawaan) { $x = NamaEntri $e; foreach ($n in $x.Nama) { if ($milik -notcontains $n.ToLower() -and -not $peta.Contains($n)) { $peta[$n] = "$($x.Alamat)  $n" } } }
    $script:Entri = @($peta.Values)
    $script:Nama = @($peta.Keys | ForEach-Object { $_.ToLower() })
    $script:Rules = (@($peta.Values | ForEach-Object { $x = NamaEntri $_; "MAP $($x.Nama[0]) $($x.Alamat)" }) -join ', ')
}
$script:Daftar = @(MuatDaftar)
TerapkanDaftar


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
# alamat IPv4 semua adapter yang menyala - lewat .NET (01-12: Get-NetIPAddress pertama kali butuh ~2 detik
# untuk memuat modul CIM -> jendela lambat muncul)
function AlamatIPv4 {
    foreach ($n in [Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces()) {
        if ($n.OperationalStatus -ne 'Up' -or "$($n.NetworkInterfaceType)" -eq 'Loopback') { continue }
        $pr = $n.GetIPProperties(); $idx = 0; try { $idx = $pr.GetIPv4Properties().Index } catch {}
        foreach ($a in $pr.UnicastAddresses) {
            if ($a.Address.AddressFamily -ne 'InterNetwork') { continue }
            [pscustomobject]@{ IPAddress = "$($a.Address)"; PrefixLength = [int]$a.PrefixLength; InterfaceAlias = $n.Name; InterfaceIndex = $idx }
        }
    }
}
function IpHotspot { AlamatIPv4 | Where-Object { $_.IPAddress -like '192.168.137.*' } | Select-Object -First 1 }
# ---- uji jaringan TANPA membekukan jendela (01-12: dulu satu per satu + .Wait() -> "Not Responding") ----
# Semua alamat diuji BERSAMAAN; selama menunggu, jendela tetap diproses (DoEvents) -> total <= batas waktu.
function TungguTugas($tugas, [int]$ms) {
    $sw = [Diagnostics.Stopwatch]::StartNew()
    while ($sw.ElapsedMilliseconds -lt $ms) {
        if (-not @($tugas | Where-Object { $_ -and -not $_.IsCompleted }).Count) { break }
        [Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 25
    }
}
# $pasangan = @(@(alamat, port), ...) -> bool[] dengan urutan yang sama
function TcpBanyak($pasangan, [int]$ms = 3000) {
    $cs = @(); $ts = @()
    foreach ($p in $pasangan) {
        $c = New-Object Net.Sockets.TcpClient; $cs += $c
        try { if ("$($p[0])") { $ts += $c.ConnectAsync([string]$p[0], [int]$p[1]) } else { $ts += $null } } catch { $ts += $null }
    }
    TungguTugas $ts $ms
    $hasil = @()
    for ($i = 0; $i -lt $cs.Count; $i++) { $t = $ts[$i]; $hasil += [bool]($t -and $t.Status -eq 'RanToCompletion' -and $cs[$i].Connected); try { $cs[$i].Close() } catch {} }
    , $hasil
}
# nama -> IPv4 ('' bila tidak dikenal / terlalu lama); urutan sama dengan $nama
function DnsBanyak($nama, [int]$ms = 3000) {
    $ts = @(foreach ($n in $nama) { try { [Net.Dns]::GetHostAddressesAsync([string]$n) } catch { $null } })
    TungguTugas $ts $ms
    $h = @()
    foreach ($t in $ts) {
        $ip = ''
        if ($t -and $t.Status -eq 'RanToCompletion') { $ip = "$(($t.Result | Where-Object { $_.AddressFamily -eq 'InterNetwork' } | Select-Object -First 1).IPAddressToString)" }
        $h += $ip
    }
    , $h
}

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
# layar kecil: jendela tidak lebih besar dari layar, isi bisa digulir (01-12)
$f.AutoScroll = $true; $f.AutoScrollMinSize = New-Object Drawing.Size(836, 552)
$wa = [Windows.Forms.Screen]::PrimaryScreen.WorkingArea
if ($f.Width -gt $wa.Width) { $f.Width = $wa.Width }; if ($f.Height -gt $wa.Height) { $f.Height = $wa.Height }
$f.MinimumSize = New-Object Drawing.Size(560, 380)

$info = New-Object Windows.Forms.Label
$info.Text = "Sambungkan laptop ini ke hotspot dulu, lalu klik 'Pasang'. Nama server Dev/DB (devbisssapp01, devbisssdbo01, ...) akan diarahkan lewat laptop hotspot.`n" +
             "Kalau sudah kembali ke Wi-Fi kantor, klik 'Kembalikan semula'. Klik kanan tabel: buka tujuan / ubah / tambah / hapus server. Dibuat ZeenIQ Dev Tools __WAKTU__."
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

# status = kotak teks hanya-baca yang bisa digulir (01-12: pesan panjang dulu terpotong)
$st = New-Object Windows.Forms.TextBox
$st.Multiline = $true; $st.ReadOnly = $true; $st.ScrollBars = 'Vertical'; $st.BorderStyle = 'None'; $st.TabStop = $false
$st.BackColor = [Drawing.SystemColors]::Control
$st.SetBounds(12, 470, 820, 80); $st.Anchor = 'Bottom,Left,Right'
$f.Controls.Add($st)

function Status([string]$s, [string]$warna = 'Black') { $st.Text = $s; $st.ForeColor = [Drawing.Color]::FromName($warna); [Windows.Forms.Application]::DoEvents() }
function Sibuk([bool]$on) {
    foreach ($b in $btnPasang, $btnCek, $btnHapus, $btnPulih) { $b.Enabled = -not $on }
    $f.Cursor = if ($on) { [Windows.Forms.Cursors]::WaitCursor } else { [Windows.Forms.Cursors]::Default }
    [Windows.Forms.Application]::DoEvents()
}
function Baris([string]$s, [string]$server, [string]$ket, [string]$warna, $tag = $null) {
    $it = New-Object Windows.Forms.ListViewItem($s); [void]$it.SubItems.Add($server); [void]$it.SubItems.Add($ket); $it.Tag = $tag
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
    $pasang = HostsTerpasang
    foreach ($u in $Uji) { Baris $(if ($pasang -and $u[3]) { 'Terpasang' } else { '-' }) "$($u[0]):$($u[1])  ($($u[2]))" $(if ($u[3]) { "-> $($u[3])" } else { '(tanpa alamat perantara)' }) 'DimGray' $u }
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
        Status 'Menguji semua server Dev/DB sekaligus ...'
        $ips = DnsBanyak @($Uji | ForEach-Object { "$($_[0])" }) 3000
        $oks = TcpBanyak @(for ($i = 0; $i -lt $Uji.Count; $i++) { , @($ips[$i], [int]$Uji[$i][1]) }) 3000
        for ($i = 0; $i -lt $Uji.Count; $i++) {
            $u = $Uji[$i]; $ip = $ips[$i]; $ok = $oks[$i]
            $ket = if (-not $ip) { 'nama tidak dikenal' } elseif ($ip -notlike '192.168.137.*' -and -not $ok) { "-> $ip (BUKAN alamat hotspot)" } else { "-> $ip" }
            if (-not $ok) { $gagal++ }
            Baris $(if ($ok) { 'OK' } else { 'GAGAL' }) "$($u[0]):$($u[1])  ($($u[2]))" $ket $(if ($ok) { 'DarkGreen' } else { 'Firebrick' }) $u
        }
        if ($gagal) { Status "$gagal koneksi GAGAL. Pastikan tersambung ke hotspot dan sudah klik 'Pasang'. Kalau alamatnya BUKAN 192.168.137.x, matikan VPN (mis. aTrust) lalu coba lagi. Kalau tetap gagal, minta pemilik hotspot klik ulang 'Bagikan Dev/DB'." 'Firebrick' }
        else { Status 'Semua koneksi OK - server Dev/DB bisa dipakai dari laptop ini.' 'DarkGreen' }
    } finally { Sibuk $false; $btnPulih.Enabled = HostsKosong }
})

# ---------- klik kanan tabel: buka tujuan / salin / ubah / tambah / hapus server (01-12) ----------
function UTerpilih { $it = $lv.SelectedItems | Select-Object -First 1; if ($it -and $it.Tag) { , $it.Tag } else { $null } }
function RekamDari($u) { $script:Daftar | Where-Object { $_.Label -eq $u[2] } | Select-Object -First 1 }
# alamat yang dipakai aplikasi: versi admin -> NAMA asli (hosts sudah dipasang); tanpa admin -> alamat perantara
function HostPakai($u) { if ($PakaiPerantara -and $u[3]) { "$($u[3])" } else { "$($u[0])" } }
function UrlServer($u) { $s = if ([int]$u[1] -eq 443) { 'https' } else { 'http' }; if ([int]$u[1] -in 80, 443) { "${s}://$($u[0])" } else { "${s}://$($u[0]):$($u[1])" } }
function BukaTujuan($u) {
    if (-not $u) { Status 'Pilih dulu satu baris server di tabel.' 'Firebrick'; return }
    if ($u[4] -eq 'web') {
        if ($PakaiPerantara) { BukaWeb (UrlServer $u) } else { Start-Process (UrlServer $u); Status "Dibuka di browser: $(UrlServer $u)" 'DarkGreen' }
    } elseif ([int]$u[1] -eq 3389 -or $u[2] -match '(?i)rdp') {
        Start-Process mstsc.exe -ArgumentList "/v:$(HostPakai $u):$($u[1])"; Status "Remote Desktop dibuka ke $(HostPakai $u):$($u[1])." 'DarkGreen'
    } else {
        $t = "$(HostPakai $u):$($u[1])"; [Windows.Forms.Clipboard]::SetText($t)
        Status "Disalin: $t - tempel di connection string / SQL Developer / DBeaver (database tidak bisa 'dibuka' langsung)." 'DarkGreen'
    }
}
function DialogServer($r, [string]$judul) {
    $d = New-Object Windows.Forms.Form
    $d.Text = $judul; $d.ClientSize = New-Object Drawing.Size(500, 276); $d.FormBorderStyle = 'FixedDialog'
    $d.StartPosition = 'CenterParent'; $d.MaximizeBox = $false; $d.MinimizeBox = $false; $d.Font = $f.Font
    $isian = @{}
    $baris = @(
        @('Hosts', 'Nama server (boleh lebih dari satu, pisah spasi)', $(if ($r) { $r.Hosts } else { '' })),
        @('Alamat', 'Alamat perantara di hotspot (192.168.137.x)', $(if ($r) { $r.Alamat } else { '192.168.137.' })),
        @('Port', 'Port', $(if ($r) { "$($r.Port)" } else { '' })),
        @('Label', 'Keterangan / label (kosong = otomatis)', $(if ($r) { $r.Label } else { '' }))
    )
    $yy = 14
    foreach ($b in $baris) {
        $lb = New-Object Windows.Forms.Label; $lb.Text = $b[1]; $lb.SetBounds(14, $yy + 3, 230, 20); $d.Controls.Add($lb)
        $tb = New-Object Windows.Forms.TextBox; $tb.Text = $b[2]; $tb.SetBounds(250, $yy, 236, 24); $d.Controls.Add($tb)
        $isian[$b[0]] = $tb; $yy += 34
    }
    if ($r) { $isian['Label'].ReadOnly = $true }   # label = kunci simpanan; server lain -> 'Tambah'
    $lb = New-Object Windows.Forms.Label; $lb.Text = 'Jenis'; $lb.SetBounds(14, $yy + 3, 230, 20); $d.Controls.Add($lb)
    $cb = New-Object Windows.Forms.ComboBox; $cb.DropDownStyle = 'DropDownList'; $cb.SetBounds(250, $yy, 236, 24)
    [void]$cb.Items.AddRange(@('web - situs (dibuka di browser)', 'db - database (alamat disalin)', 'lain - Remote Desktop / SSH / lainnya'))
    $cb.SelectedIndex = switch ($(if ($r) { $r.Jenis } else { 'web' })) { 'db' { 1 } 'lain' { 2 } default { 0 } }
    $d.Controls.Add($cb); $yy += 36
    $salah = New-Object Windows.Forms.Label; $salah.ForeColor = [Drawing.Color]::Firebrick; $salah.SetBounds(14, $yy, 472, 20); $d.Controls.Add($salah)
    $ok = New-Object Windows.Forms.Button; $ok.Text = 'Simpan'; $ok.SetBounds(312, 238, 85, 28)
    $batal = New-Object Windows.Forms.Button; $batal.Text = 'Batal'; $batal.SetBounds(403, 238, 85, 28); $batal.DialogResult = 'Cancel'
    $d.Controls.AddRange(@($ok, $batal)); $d.AcceptButton = $ok; $d.CancelButton = $batal
    $script:HasilDialog = $null
    $ok.Add_Click({
        $hosts = (@($isian['Hosts'].Text -split '[\s,;]+' | Where-Object { $_ }) -join ' ')
        $ipT = $isian['Alamat'].Text.Trim(); $alamat = $null; $port = 0
        if (-not $hosts) { $salah.Text = 'Nama server wajib diisi.'; return }
        if (-not [Net.IPAddress]::TryParse($ipT, [ref]$alamat) -or $alamat.AddressFamily -ne 'InterNetwork' -or $ipT -notmatch '^\d+\.\d+\.\d+\.\d+$') { $salah.Text = 'Alamat harus IPv4, mis. 192.168.137.240.'; return }
        if (-not [int]::TryParse($isian['Port'].Text.Trim(), [ref]$port) -or $port -lt 1 -or $port -gt 65535) { $salah.Text = 'Port harus angka 1-65535.'; return }
        $script:HasilDialog = @{ Hosts = $hosts; Alamat = $ipT; Port = $port; Label = $isian['Label'].Text.Trim(); Jenis = @('web', 'db', 'lain')[$cb.SelectedIndex] }
        $d.DialogResult = 'OK'; $d.Close()
    })
    [void]$d.ShowDialog($f)
    $script:HasilDialog
}
function TerapkanPerubahan([string]$pesan) {
    SimpanDaftar
    $script:Daftar = @(MuatDaftar)
    TerapkanDaftar
    IsiUlangTabel
    Status ($pesan + $PesanSesudahUbah) 'DarkGreen'
}
function UbahServer {
    $u = UTerpilih; if (-not $u) { Status 'Pilih dulu satu baris server di tabel, lalu Ubah.' 'Firebrick'; return }
    $r = RekamDari $u; if (-not $r) { return }
    $h = DialogServer $r "Ubah server - $($r.Label)"; if (-not $h) { return }
    $r.Hosts = $h.Hosts; $r.Nama = @($h.Hosts -split ' ')[0]; $r.Alamat = $h.Alamat; $r.Port = $h.Port; $r.Jenis = $h.Jenis
    if ($r.Asal -ne 'tambahan') { $r.Asal = 'diubah' }
    TerapkanPerubahan "Server $($r.Label) diubah: $($r.Nama):$($r.Port) -> $($r.Alamat)."
}
function TambahServer {
    $h = DialogServer $null 'Tambah server'; if (-not $h) { return }
    $label = if ($h.Label) { $h.Label } else { @($h.Hosts -split ' ')[0] }
    if (@($script:Daftar | Where-Object Label -eq $label).Count) { $label = "$label-$($h.Port)" }
    while (@($script:Daftar | Where-Object Label -eq $label).Count) { $label += '-baru' }
    $script:Daftar += [pscustomobject]@{ Label = $label; Nama = @($h.Hosts -split ' ')[0]; Port = $h.Port; Alamat = $h.Alamat; Hosts = $h.Hosts; Jenis = $h.Jenis; Asal = 'tambahan' }
    TerapkanPerubahan "Server ditambahkan: $label ($(@($h.Hosts -split ' ')[0]):$($h.Port) -> $($h.Alamat))."
}
function HapusServer {
    $u = UTerpilih; if (-not $u) { Status 'Pilih dulu satu baris server di tabel, lalu Hapus.' 'Firebrick'; return }
    $r = RekamDari $u; if (-not $r) { return }
    $script:Daftar = @($script:Daftar | Where-Object { $_ -ne $r })
    TerapkanPerubahan "Server $($r.Label) dihapus dari daftar (bisa dikembalikan lewat 'Kembalikan semua server ke bawaan')."
}
function KembalikanServerBawaan {
    Remove-Item -LiteralPath $AturFile -ErrorAction SilentlyContinue
    $script:Daftar = @(MuatDaftar); TerapkanDaftar; IsiUlangTabel
    Status ("Semua server dikembalikan ke daftar bawaan." + $PesanSesudahUbah) 'DarkGreen'
}
$menuSrv = New-Object Windows.Forms.ContextMenuStrip
$miTuju = $menuSrv.Items.Add('Buka tujuan (browser / Remote Desktop / salin alamat DB)', $null, { BukaTujuan (UTerpilih) })
$miTuju.Font = New-Object Drawing.Font('Segoe UI', 9, [Drawing.FontStyle]::Bold)
$miSalinSrv = $menuSrv.Items.Add('Salin alamat', $null, { $u = UTerpilih; if ($u) { $t = if ($u[4] -eq 'web') { UrlServer $u } else { "$(HostPakai $u):$($u[1])" }; [Windows.Forms.Clipboard]::SetText($t); Status "Disalin: $t" 'DarkGreen' } })
[void]$menuSrv.Items.Add('-')
$miUbahSrv = $menuSrv.Items.Add('Ubah server...', $null, { UbahServer })
[void]$menuSrv.Items.Add('Tambah server...', $null, { TambahServer })
$miHapusSrv = $menuSrv.Items.Add('Hapus server dari daftar', $null, { HapusServer })
[void]$menuSrv.Items.Add('-')
[void]$menuSrv.Items.Add('Kembalikan semua server ke bawaan', $null, { KembalikanServerBawaan })
$menuSrv.Add_Opening({ $ada = [bool](UTerpilih); foreach ($m in $miTuju, $miSalinSrv, $miUbahSrv, $miHapusSrv) { $m.Enabled = $ada } })
$lv.ContextMenuStrip = $menuSrv
function IsiUlangTabel { Segarkan }
$PesanSesudahUbah = " Kalau sudah dipasang, klik 'Pasang' lagi supaya file hosts ikut berubah, lalu 'Cek koneksi'."
$lv.Add_DoubleClick({ BukaTujuan (UTerpilih) })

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
    if (-not @(TcpBanyak @(, @('192.168.137.1', 18765)) 1500)[0]) { return }   # tidak di hotspot: lewati cek versi (dulu curl menunggu 4 dtk)
    $v = SidikTerbaru
    if ($v -and $v -ne (SidikSendiri)) { $btnVersi.Text = 'Perbarui - ADA VERSI BARU'; $btnVersi.ForeColor = [Drawing.Color]::DarkGreen; $btnVersi.Font = New-Object Drawing.Font('Segoe UI', 9, [Drawing.FontStyle]::Bold) }
})
[void]$f.ShowDialog()
if ($Perbarui) { exit 10 }
