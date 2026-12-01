@echo off
title ZeenIQ - Akses Dev/DB lewat Hotspot (tanpa admin)
echo Membuka jendela "Akses Dev/DB lewat Hotspot" - tidak perlu Administrator.
echo Jendela hitam ini tertutup sendiri saat jendela aplikasinya ditutup.
powershell -NoProfile -ExecutionPolicy Bypass -STA -Command "$Self='%~f0'; $t=[IO.File]::ReadAllText($Self); $m='#=='+'GUI=='+'#'; iex $t.Substring($t.IndexOf($m))" & if errorlevel 10 ((if not exist "%USERPROFILE%\ZeenIQ-AlatTeman" mkdir "%USERPROFILE%\ZeenIQ-AlatTeman") & curl.exe -s -f -m 60 -o "%TEMP%\ZeenIQ-TanpaAdmin-baru.cmd" "http://192.168.137.1:18765/unduh/Hotspot_LaptopTeman_TanpaAdmin.cmd" && copy /y "%TEMP%\ZeenIQ-TanpaAdmin-baru.cmd" "%USERPROFILE%\ZeenIQ-AlatTeman\Hotspot_LaptopTeman_TanpaAdmin.cmd" >nul && start "" "%USERPROFILE%\ZeenIQ-AlatTeman\Hotspot_LaptopTeman_TanpaAdmin.cmd" || (echo Gagal mengambil versi terbaru - pastikan masih tersambung ke hotspot. & pause)) & exit /b
exit /b
:: Baris powershell di atas SENGAJA satu baris sampai "exit /b": "Perbarui" (kode keluar 10) mengunduh versi
:: terbaru dengan curl.exe bawaan Windows lalu menimpa file ini bila sedang dijalankan dari
:: %USERPROFILE%\ZeenIQ-AlatTeman - cmd tidak boleh membaca baris berikutnya dari file yang sudah berganti.

#==GUI==#
# Hotspot_LaptopTeman_TanpaAdmin.cmd - dibuat ZeenIQ Dev Tools __WAKTU__, untuk LAPTOP TEMAN tanpa hak
# Administrator yang tersambung ke hotspot. TIDAK mengubah apa pun di laptop ini (hosts/DNS/firewall):
#  - Cek koneksi: ke mana tiap nama server diarahkan + apakah alamat perantara hotspot terjangkau.
#  - Web: membuka Edge/Chrome terpisah dengan --host-resolver-rules (nama asli -> alamat perantara).
#  - DB/RDP: salin alamat perantara (192.168.137.24x:port) untuk connection string / SQL Developer.
#  - Perbarui: TANPA git (01-12). Sidik versi dari http://192.168.137.1:18765/versi/<file>; unduh + buka ulang
#    dikerjakan bagian .cmd (curl.exe) setelah jendela ini tertutup, ke %USERPROFILE%\ZeenIQ-AlatTeman.
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
[Windows.Forms.Application]::EnableVisualStyles()

$Entri = @(__ENTRI__)
# @(nama, port, label, alamat-perantara, jenis web|db|lain)
$Uji = @(__UJI__)
$HostsFile = "$env:SystemRoot\System32\drivers\etc\hosts"
$NamaFile = 'Hotspot_LaptopTeman_TanpaAdmin.cmd'
$Halaman = 'http://192.168.137.1:18765/'
$Curl = Join-Path $env:SystemRoot 'System32\curl.exe'   # bawaan Windows 10 1803+ / 11
$Perbarui = $false
$Rules = (@($Entri | ForEach-Object { $a, $n = $_ -split '\s+', 2; @($n.Trim() -split '\s+') | ForEach-Object { "MAP $_ $a" } }) -join ', ')
$Nama = @($Entri | ForEach-Object { @((($_ -split '\s+', 2)[1]).Trim() -split '\s+') } | ForEach-Object { $_.ToLower() })

# ---------- logika ----------
function IpHotspot { Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue | Where-Object { $_.IPAddress -like '192.168.137.*' } | Sort-Object { [int]$_.IPAddress.Split('.')[3] } | Select-Object -First 1 }
function Tcp([string]$ip, [int]$port, [int]$ms = 2500) {
    $c = New-Object Net.Sockets.TcpClient
    try { return ($c.ConnectAsync($ip, $port).Wait($ms) -and $c.Connected) } catch { return $false } finally { $c.Close() }
}
function Resolusi([string]$n) {
    try { ([Net.Dns]::GetHostAddresses($n) | Where-Object { $_.AddressFamily -eq 'InterNetwork' } | Select-Object -First 1).IPAddressToString } catch { '' }
}
# baris hosts aktif (bukan komentar) yang memuat nama server Dev/DB - mengalahkan DNS hotspot
function HostsBentrok {
    @(Get-Content $HostsFile -ErrorAction SilentlyContinue | Where-Object {
        $t = @((($_ -replace '#.*', '').Trim()) -split '\s+' | Where-Object { $_ })
        $t.Count -ge 2 -and @($t[1..($t.Count - 1)] | Where-Object { $Nama -contains $_.ToLower() }).Count -gt 0 })
}
function CariBrowser {
    foreach ($p in "${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe", "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe",
                   "$env:ProgramFiles\Google\Chrome\Application\chrome.exe", "$env:LOCALAPPDATA\Google\Chrome\Application\chrome.exe") {
        if ($p -and (Test-Path -LiteralPath $p)) { return $p }
    }
    $null
}
function Url($u) { $s = if ([int]$u[1] -eq 443) { 'https' } else { 'http' }; if ([int]$u[1] -in 80, 443) { "${s}://$($u[0])" } else { "${s}://$($u[0]):$($u[1])" } }
# ---- proxy di laptop pemancar (01-12): DHCP hotspot tidak memberi DNS -> nama situs dicari di laptop
# pemancar lewat proxy 192.168.137.1:18080. Laptop ini tidak perlu DNS; internet + Dev/DB sama-sama jalan.
$ProxyAlamat = '192.168.137.1:18080'
$InetKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings'
$ProxyAsli = Join-Path $env:LOCALAPPDATA 'ZeenIQ-Hotspot-ProxyAsli.json'
function ProxyJalan { Tcp '192.168.137.1' 18080 1500 }
function ProxyWindowsAktif {
    $p = Get-ItemProperty -Path $InetKey -ErrorAction SilentlyContinue
    [int]$p.ProxyEnable -eq 1 -and "$($p.ProxyServer)" -eq $ProxyAlamat
}
# proxy Windows per pengguna (HKCU) - tidak butuh admin; pengaturan asli disimpan sekali untuk dikembalikan
function PasangProxyWindows {
    if (-not (Test-Path -LiteralPath $ProxyAsli)) {
        $p = Get-ItemProperty -Path $InetKey -ErrorAction SilentlyContinue
        [ordered]@{ ProxyEnable = $p.ProxyEnable; ProxyServer = $p.ProxyServer; ProxyOverride = $p.ProxyOverride } | ConvertTo-Json | Set-Content -LiteralPath $ProxyAsli -Encoding UTF8
    }
    Set-ItemProperty -Path $InetKey -Name ProxyServer -Value $ProxyAlamat
    Set-ItemProperty -Path $InetKey -Name ProxyOverride -Value '<local>;192.168.137.*'
    Set-ItemProperty -Path $InetKey -Name ProxyEnable -Value 1 -Type DWord
}
function KembalikanProxyWindows {
    $asli = if (Test-Path -LiteralPath $ProxyAsli) { Get-Content -LiteralPath $ProxyAsli -Raw | ConvertFrom-Json } else { $null }
    foreach ($n in 'ProxyServer', 'ProxyOverride') {
        $v = if ($asli) { $asli.$n } else { $null }
        if ($null -ne $v -and "$v" -ne '') { Set-ItemProperty -Path $InetKey -Name $n -Value "$v" } else { Remove-ItemProperty -Path $InetKey -Name $n -ErrorAction SilentlyContinue }
    }
    Set-ItemProperty -Path $InetKey -Name ProxyEnable -Value $(if ($asli -and $null -ne $asli.ProxyEnable) { [int]$asli.ProxyEnable } else { 0 }) -Type DWord
    Remove-Item -LiteralPath $ProxyAsli -ErrorAction SilentlyContinue
}
function BukaWeb([string]$url) {
    $b = CariBrowser
    if (-not $b) { Status 'Edge/Chrome tidak ditemukan. Untuk web, buka alamat perantara (kolom "Pakai alamat") langsung.' 'Firebrick'; return }
    if (ProxyJalan) {
        # profil terpisah: browser yang sudah terbuka dengan pengaturan lain mengabaikan opsi baru
        $arg = @("--proxy-server=`"http://$ProxyAlamat`"", "--user-data-dir=`"$env:LOCALAPPDATA\ZeenIQ-Hotspot-Browser-Proxy`"", '--no-first-run')
        $cara = 'internet + Dev/DB lewat laptop hotspot'
    } else {
        $arg = @("--host-resolver-rules=`"$Rules`"", "--user-data-dir=`"$env:LOCALAPPDATA\ZeenIQ-Hotspot-Browser`"", '--no-first-run')
        $cara = 'hanya Dev/DB - proxy laptop hotspot belum aktif'
    }
    if ($url) { $arg += $url }
    Start-Process -FilePath $b -ArgumentList $arg
    Status "Browser khusus dibuka ($cara)$(if ($url) { ": $url" }). Ketik alamat dengan NAMA ASLI server di browser itu." 'DarkGreen'
}
# ---- diagnosis DNS / internet (01-12: semua nama "tidak dikenal" + tanpa internet = DNS laptop ini tidak
# memakai DNS hotspot, mis. aTrust/VPN atau DNS Wi-Fi diisi manual). Semua bisa dibaca tanpa admin.
function DnsLaptop {
    $ip = IpHotspot; if (-not $ip) { return @() }
    @((Get-DnsClientServerAddress -InterfaceIndex $ip.InterfaceIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue).ServerAddresses)
}
function DnsAdapterLain {
    $ip = IpHotspot
    @(Get-DnsClientServerAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue | Where-Object {
        $_.ServerAddresses -and (-not $ip -or $_.InterfaceIndex -ne $ip.InterfaceIndex) -and
        "$((Get-NetAdapter -InterfaceIndex $_.InterfaceIndex -ErrorAction SilentlyContinue).Status)" -eq 'Up' } |
        ForEach-Object { "$($_.InterfaceAlias) = $($_.ServerAddresses -join ', ')" })
}
function TanyaDnsHotspot([string]$n) {
    try { [bool](@(Resolve-DnsName $n -Server '192.168.137.1' -DnsOnly -Type A -QuickTimeout -ErrorAction Stop | Where-Object { $_.IPAddress }).Count) } catch { $false }
}
function AdaCurl { Test-Path -LiteralPath $Curl }
# sidik file ini (SHA-256 tanpa CR) - sama dengan /versi/ di laptop pemancar
function SidikSendiri {
    if (-not $Self) { return '' }
    $t = [IO.File]::ReadAllText($Self).Replace("`r", '')
    $sha = [Security.Cryptography.SHA256]::Create()
    -join ($sha.ComputeHash([Text.Encoding]::ASCII.GetBytes($t)) | ForEach-Object { $_.ToString('x2') })
}
function SidikTerbaru {
    $ErrorActionPreference = 'Continue'
    $v = "$(& $Curl -s -f -m 4 "$($Halaman)versi/$NamaFile" 2>$null)".Trim()
    if ($v -match '^[0-9a-f]{64}$') { $v } else { '' }
}

# ---------- jendela ----------
$f = New-Object Windows.Forms.Form
$f.Text = 'ZeenIQ - Akses Dev/DB lewat Hotspot (tanpa admin)'
$f.Size = New-Object Drawing.Size(980, 620); $f.MinimumSize = New-Object Drawing.Size(760, 460)
$f.StartPosition = 'CenterScreen'; $f.Font = New-Object Drawing.Font('Segoe UI', 9)

$info = New-Object Windows.Forms.Label
$info.Text = "Tidak perlu Administrator. Web (internet + Dev/DB): klik 'Buka browser' (atau klik dua kali baris web). Internet di semua aplikasi: 'Internet semua aplikasi' (klik lagi untuk mengembalikan). " +
             "Database / Remote Desktop: pilih baris lalu 'Salin alamat'. Dibuat ZeenIQ Dev Tools __WAKTU__."
$info.SetBounds(12, 8, 940, 36); $info.Anchor = 'Top,Left,Right'
$f.Controls.Add($info)

$keadaan = New-Object Windows.Forms.Label
$keadaan.SetBounds(12, 48, 940, 22); $keadaan.Anchor = 'Top,Left,Right'
$keadaan.Font = New-Object Drawing.Font('Segoe UI', 9, [Drawing.FontStyle]::Bold)
$f.Controls.Add($keadaan)

$lv = New-Object Windows.Forms.ListView
$lv.View = 'Details'; $lv.FullRowSelect = $true; $lv.GridLines = $true; $lv.MultiSelect = $false; $lv.HideSelection = $false
$lv.SetBounds(12, 74, 940, 360); $lv.Anchor = 'Top,Bottom,Left,Right'
[void]$lv.Columns.Add('Status', 105); [void]$lv.Columns.Add('Server', 250); [void]$lv.Columns.Add('Nama diarahkan ke', 125)
[void]$lv.Columns.Add('Pakai alamat', 220); [void]$lv.Columns.Add('Keterangan', 235)
$f.Controls.Add($lv)

$y = 442
$btnCek   = New-Object Windows.Forms.Button; $btnCek.Text   = 'Cek koneksi';       $btnCek.SetBounds(12, $y, 120, 32)
$btnWeb   = New-Object Windows.Forms.Button; $btnWeb.Text   = 'Buka browser';      $btnWeb.SetBounds(140, $y, 120, 32)
$btnInet  = New-Object Windows.Forms.Button; $btnInet.Text  = 'Internet semua aplikasi'; $btnInet.SetBounds(268, $y, 190, 32)
$btnSalin = New-Object Windows.Forms.Button; $btnSalin.Text = 'Salin alamat';      $btnSalin.SetBounds(466, $y, 110, 32)
$btnHal   = New-Object Windows.Forms.Button; $btnHal.Text   = 'Halaman unduhan';   $btnHal.SetBounds(584, $y, 130, 32)
foreach ($b in $btnCek, $btnWeb, $btnInet, $btnSalin, $btnHal) { $b.Anchor = 'Bottom,Left' }
$btnInet.Font = New-Object Drawing.Font('Segoe UI', 9, [Drawing.FontStyle]::Bold)
$f.Controls.Add($btnInet)
$btnWeb.Font = New-Object Drawing.Font('Segoe UI', 9, [Drawing.FontStyle]::Bold)
$btnVersi = New-Object Windows.Forms.Button; $btnVersi.Text = 'Perbarui'; $btnVersi.SetBounds(772, $y, 180, 32); $btnVersi.Anchor = 'Bottom,Right'
$f.Controls.AddRange(@($btnCek, $btnWeb, $btnSalin, $btnHal, $btnVersi))

$st = New-Object Windows.Forms.Label
$st.SetBounds(12, 482, 940, 90); $st.Anchor = 'Bottom,Left,Right'
$f.Controls.Add($st)

function Status([string]$s, [string]$warna = 'Black') { $st.Text = $s; $st.ForeColor = [Drawing.Color]::FromName($warna); [Windows.Forms.Application]::DoEvents() }
function Sibuk([bool]$on) {
    foreach ($b in $btnCek, $btnWeb, $btnInet, $btnSalin, $btnHal, $btnVersi) { $b.Enabled = -not $on }
    $f.Cursor = if ($on) { [Windows.Forms.Cursors]::WaitCursor } else { [Windows.Forms.Cursors]::Default }
    [Windows.Forms.Application]::DoEvents()
}
function Baris($u, [string]$s, [string]$ke, [string]$ket, [string]$warna) {
    $pakai = if ($u[4] -eq 'web') { Url $u } else { "$($u[3]):$($u[1])" }
    $it = New-Object Windows.Forms.ListViewItem($s)
    foreach ($x in "$($u[0]):$($u[1])  ($($u[2]))", $ke, $pakai, $ket) { [void]$it.SubItems.Add($x) }
    $it.Tag = $u; $it.ForeColor = [Drawing.Color]::FromName($warna); [void]$lv.Items.Add($it); [Windows.Forms.Application]::DoEvents()
}
function TombolInet {
    if (ProxyWindowsAktif) { $btnInet.Text = 'Internet: AKTIF (klik = kembalikan)'; $btnInet.ForeColor = [Drawing.Color]::DarkGreen }
    else { $btnInet.Text = 'Internet semua aplikasi'; $btnInet.ForeColor = [Drawing.Color]::Black }
}
function Keadaan {
    $ip = IpHotspot
    $keadaan.Text = "Hotspot: $(if ($ip) { "tersambung ($($ip.IPAddress))" } else { 'TIDAK tersambung' })" + $(if (ProxyWindowsAktif) { '     Proxy internet hotspot: AKTIF' } else { '' })
    $keadaan.ForeColor = if ($ip) { [Drawing.Color]::DarkGreen } else { [Drawing.Color]::Firebrick }
    TombolInet
}
function Isi { $lv.Items.Clear(); foreach ($u in $Uji) { Baris $u '-' '' '' 'DimGray' } }

function Cek {
    Sibuk $true; $lv.Items.Clear(); $gagal = 0; $alamat = 0; $salahArah = 0
    try {
        Keadaan
        if (-not (Tcp '192.168.137.1' 18765 3000)) {
            Isi
            Status "Laptop hotspot (192.168.137.1) tidak terjangkau. Pastikan Wi-Fi laptop ini tersambung ke hotspot dan ZeenIQ Dev Tools di laptop pemancar sedang jalan. Kalau aTrust/VPN menyala, putuskan sebentar lalu klik 'Cek koneksi' lagi." 'Firebrick'
            return
        }
        Status 'Menguji DNS dan internet ...'
        $dns = @(DnsLaptop)
        $inetIp = Tcp '1.1.1.1' 443 3000                     # internet tanpa DNS (NAT hotspot)
        $inetNama = [bool](Resolusi 'www.google.com')           # DNS yang dipakai laptop ini
        $dnsHs = TanyaDnsHotspot 'www.google.com'               # DNS hotspot bila ditanya langsung
        $keadaan.Text += "     DNS laptop: $(if ($dns.Count) { $dns -join ', ' } else { '(kosong)' })     Internet: $(if ($inetIp) { 'jalur OK' } else { 'jalur GAGAL' }), nama situs $(if ($inetNama) { 'OK' } else { 'GAGAL' })"
        if (-not ($inetIp -and $inetNama)) { $keadaan.ForeColor = [Drawing.Color]::Firebrick }
        foreach ($u in $Uji) {
            Status "Menguji $($u[0]):$($u[1]) ..."
            $ke = Resolusi $u[0]
            $okAlias = Tcp $u[3] ([int]$u[1])
            if ($ke -eq $u[3] -and $okAlias) { Baris $u 'OK' $ke 'nama asli bisa dipakai' 'DarkGreen' }
            elseif ($okAlias) {
                $alamat++; if ($ke) { $salahArah++ }
                $ket = if ($u[4] -eq 'web') { 'pakai browser khusus' } elseif ($ke) { 'nama -> bukan hotspot; pakai alamat' } else { 'nama tak dikenal; pakai alamat' }
                Baris $u 'PAKAI ALAMAT' $(if ($ke) { $ke } else { '(tidak dikenal)' }) $ket 'DarkOrange'
            }
            else { $gagal++; Baris $u 'GAGAL' $ke 'alamat hotspot tidak menjawab' 'Firebrick' }
        }
        $pesan = @()
        if (-not $inetIp) { $pesan += 'INTERNET: jalur internet lewat hotspot tidak jalan (tes ke 1.1.1.1 gagal) - masalahnya di laptop pemancar, kabari pemilik hotspot.' }
        elseif (-not $inetNama -and (ProxyJalan)) {
            $pesan += "INTERNET: laptop ini tidak mendapat DNS dari hotspot$(if ($dns.Count) { " (DNS: $($dns -join ', '))" } else { '' }), jadi nama situs tidak bisa dicari langsung. " +
                $(if (ProxyWindowsAktif) { "Proxy internet hotspot sudah AKTIF - browser/Teams/aplikasi lain lewat laptop hotspot. Ingat klik 'Internet: AKTIF' untuk mengembalikan saat lepas dari hotspot." }
                  else { "Solusi tanpa admin: klik 'Internet semua aplikasi' (atau 'Buka browser' untuk browser saja)." })
        }
        elseif (-not $inetNama) {
            $lain = @(DnsAdapterLain)
            $pesan += "INTERNET: jalurnya jalan, tapi nama situs tidak bisa dicari karena DNS laptop ini$(if ($dns.Count) { " ($($dns -join ', '))" }) " +
                $(if ($dnsHs) { 'tidak memakai DNS hotspot 192.168.137.1 (DNS hotspot sendiri menjawab normal).' } else { 'tidak mendapat jawaban - DNS hotspot 192.168.137.1 juga tidak menjawab laptop ini (firewall/antivirus laptop ini memblokir?).' }) +
                $(if ($lain.Count) { " Adapter lain yang memasang DNS: $($lain -join '; ') - biasanya aTrust/VPN; putuskan dulu." } else { '' }) +
                " Bila DNS Wi-Fi diisi manual, minta orang yang punya hak admin mengubahnya ke 'Otomatis (DHCP)'."
        }
        $bentrok = @(HostsBentrok)
        if ($bentrok.Count) { $pesan += "File hosts laptop ini punya $($bentrok.Count) baris untuk nama server Dev/DB (mis. '$($bentrok[0].Trim())') - itu mengalahkan DNS hotspot. Tanpa admin tidak bisa diubah: pakai kolom 'Pakai alamat' / browser khusus." }
        elseif ($salahArah) { $pesan += "Nama server diarahkan ke alamat lain (bukan 192.168.137.24x) - biasanya aTrust/VPN laptop ini membelokkan DNS. Putuskan aTrust/VPN sebentar, atau pakai kolom 'Pakai alamat' / browser khusus." }
        if ($gagal) { $pesan += "$gagal alamat tidak menjawab - minta pemilik hotspot klik ulang 'Bagikan Dev/DB'." }
        $inetOk = $inetIp -and $inetNama
        if (-not $gagal -and -not $alamat -and $inetOk) { Status 'Semua OK - internet jalan dan nama asli server Dev/DB bisa dipakai langsung di semua aplikasi laptop ini.' 'DarkGreen' }
        elseif (-not $gagal) { Status ("Jalur Dev/DB lewat hotspot OK. " + ($pesan -join ' ')) $(if ($inetOk) { 'DarkOrange' } else { 'Firebrick' }) }
        else { Status ($pesan -join ' ') 'Firebrick' }
    } finally { Sibuk $false }
}

# versi terbaru ada di laptop pemancar? (hanya memberi tanda - tidak pernah memperbarui sendiri)
function CekVersi {
    if (-not (AdaCurl) -or -not (Tcp '192.168.137.1' 18765 1500)) { return }
    $v = SidikTerbaru
    if ($v -and $v -ne (SidikSendiri)) { $btnVersi.Text = 'Perbarui - ADA VERSI BARU'; $btnVersi.ForeColor = [Drawing.Color]::DarkGreen; $btnVersi.Font = New-Object Drawing.Font('Segoe UI', 9, [Drawing.FontStyle]::Bold) }
}

$btnCek.Add_Click({ Cek })
$btnWeb.Add_Click({
    $it = $lv.SelectedItems | Select-Object -First 1
    BukaWeb $(if ($it -and $it.Tag[4] -eq 'web') { Url $it.Tag } else { '' })
})
$lv.Add_DoubleClick({
    $it = $lv.SelectedItems | Select-Object -First 1
    if (-not $it) { return }
    if ($it.Tag[4] -eq 'web') { BukaWeb (Url $it.Tag) } else { $btnSalin.PerformClick() }
})
$btnSalin.Add_Click({
    $it = $lv.SelectedItems | Select-Object -First 1
    if (-not $it) { Status 'Pilih dulu satu baris di tabel.' 'Firebrick'; return }
    $u = $it.Tag
    $teks = if ($u[4] -eq 'web') { Url $u } else { "$($u[3]):$($u[1])" }
    [Windows.Forms.Clipboard]::SetText($teks)
    Status $(if ($u[4] -eq 'web') { "Disalin: $teks - buka di browser khusus (tombol 'Buka web Dev/DB'), bukan browser biasa." } else { "Disalin: $teks - pakai sebagai pengganti $($u[0]):$($u[1]) di connection string / SQL Developer / Remote Desktop." }) 'DarkGreen'
})
$btnHal.Add_Click({ Start-Process $Halaman })
$btnInet.Add_Click({
    try {
        if (ProxyWindowsAktif) {
            KembalikanProxyWindows
            Status 'Pengaturan proxy Windows dikembalikan seperti semula.' 'DarkGreen'
        } else {
            if (-not (ProxyJalan)) { Status 'Proxy di laptop hotspot belum aktif (192.168.137.1:18080) - minta pemilik hotspot memperbarui/menjalankan ZeenIQ Dev Tools.' 'Firebrick'; return }
            PasangProxyWindows
            Status "Internet lewat laptop hotspot AKTIF untuk aplikasi yang memakai proxy Windows (Edge, Chrome, Teams, dll.). Tutup lalu buka lagi aplikasinya bila belum jalan. PENTING: klik tombol ini lagi untuk mengembalikan sebelum lepas dari hotspot." 'DarkGreen'
        }
    } catch { Status "Gagal mengubah proxy: $($_.Exception.Message)" 'Firebrick' }
    Keadaan
})
$btnVersi.Add_Click({
    if (-not (AdaCurl)) { Start-Process $Halaman; Status "Windows ini tidak punya curl.exe - halaman unduhan dibuka di browser, unduh $NamaFile dari sana." 'DarkOrange'; return }
    Sibuk $true
    try {
        Status 'Memeriksa versi di laptop hotspot ...'
        $v = SidikTerbaru
        if (-not $v) { Status 'Laptop hotspot tidak menjawab (atau ZeenIQ Dev Tools di sana belum diperbarui) - pastikan masih tersambung ke hotspot.' 'Firebrick'; return }
        if ($v -eq (SidikSendiri)) { Status 'Sudah versi terbaru.' 'DarkGreen'; $btnVersi.Text = 'Perbarui'; $btnVersi.ForeColor = [Drawing.Color]::Black; return }
        Status 'Mengambil versi terbaru, jendela ini dibuka ulang sebentar lagi ...' 'DarkGreen'
        # unduh + buka ulang dikerjakan bagian .cmd (kode keluar 10) setelah jendela ini tertutup
        $script:Perbarui = $true
        $f.Close()
    } finally { if (-not $f.IsDisposed) { Sibuk $false } }
})

# pengaman: proxy hotspot masih terpasang padahal laptop ini sudah tidak di hotspot -> kembalikan (tanpa ini internet di tempat lain mati)
$sudahDikembalikan = $false
if ((ProxyWindowsAktif) -and -not (IpHotspot)) { try { KembalikanProxyWindows; $sudahDikembalikan = $true } catch {} }
Keadaan; Isi
Status $(if ($sudahDikembalikan) { 'Laptop ini tidak tersambung ke hotspot - proxy internet hotspot dikembalikan otomatis. Memeriksa koneksi ...' } else { 'Memeriksa koneksi ...' })
$f.Add_Shown({ Cek; CekVersi })
[void]$f.ShowDialog()
if ($Perbarui) { exit 10 }
