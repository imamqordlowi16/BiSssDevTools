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
$PakaiPerantara = $true
# ---------- daftar server: bawaan + ubahan pengguna (01-12: ubah / tambah / hapus lewat klik kanan) ----------
# Ubahan disimpan per pengguna di %LOCALAPPDATA%\ZeenIQ-HotspotTanpaAdmin-Server.json sebagai SELISIH dari bawaan (Ubah / Hapus /
# Tambah) - server baru dari versi alat berikutnya tetap muncul, ubahan teman tidak hilang saat Perbarui.
$AturFile = Join-Path $env:LOCALAPPDATA 'ZeenIQ-HotspotTanpaAdmin-Server.json'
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
# alamat IPv4 semua adapter yang menyala - lewat .NET (01-12: Get-NetIPAddress / Get-DnsClientServerAddress
# pertama kali butuh ~2 detik untuk memuat modul CIM -> jendela lambat muncul)
function AlamatIPv4 {
    foreach ($n in [Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces()) {
        if ($n.OperationalStatus -ne 'Up' -or "$($n.NetworkInterfaceType)" -eq 'Loopback') { continue }
        $pr = $n.GetIPProperties(); $idx = 0; try { $idx = $pr.GetIPv4Properties().Index } catch {}
        $dns = @($pr.DnsAddresses | Where-Object { $_.AddressFamily -eq 'InterNetwork' } | ForEach-Object { "$_" })
        foreach ($a in $pr.UnicastAddresses) {
            if ($a.Address.AddressFamily -ne 'InterNetwork') { continue }
            [pscustomobject]@{ IPAddress = "$($a.Address)"; PrefixLength = [int]$a.PrefixLength; InterfaceAlias = $n.Name; InterfaceIndex = $idx; Dns = $dns }
        }
    }
}
function IpHotspot { AlamatIPv4 | Where-Object { $_.IPAddress -like '192.168.137.*' } | Sort-Object { [int]$_.IPAddress.Split('.')[3] } | Select-Object -First 1 }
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
function Tcp([string]$ip, [int]$port, [int]$ms = 2500) { @(TcpBanyak @(, @($ip, $port)) $ms)[0] }
function Resolusi([string]$n) { @(DnsBanyak @($n) 3000)[0] }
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
    @($ip.Dns)
}
function DnsAdapterLain {
    $ip = IpHotspot
    @(AlamatIPv4 | Where-Object { $_.Dns.Count -and (-not $ip -or $_.InterfaceIndex -ne $ip.InterfaceIndex) } |
        Sort-Object InterfaceAlias -Unique | ForEach-Object { "$($_.InterfaceAlias) = $($_.Dns -join ', ')" })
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
# layar kecil: jendela tidak lebih besar dari layar, isi bisa digulir (01-12)
$f.AutoScroll = $true; $f.AutoScrollMinSize = New-Object Drawing.Size(956, 574)
$wa = [Windows.Forms.Screen]::PrimaryScreen.WorkingArea
if ($f.Width -gt $wa.Width) { $f.Width = $wa.Width }; if ($f.Height -gt $wa.Height) { $f.Height = $wa.Height }
$f.MinimumSize = New-Object Drawing.Size(560, 380)

$info = New-Object Windows.Forms.Label
$info.Text = "Tidak perlu Administrator. Web (internet + Dev/DB): klik 'Buka browser' (atau klik dua kali baris web). Internet di semua aplikasi: 'Internet semua aplikasi' (klik lagi untuk mengembalikan). " +
             "Database / Remote Desktop: pilih baris lalu 'Salin alamat'. Klik kanan tabel: buka tujuan / ubah / tambah / hapus server. Dibuat ZeenIQ Dev Tools __WAKTU__."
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

# status = kotak teks hanya-baca yang bisa digulir (01-12: pesan panjang dulu terpotong)
$st = New-Object Windows.Forms.TextBox
$st.Multiline = $true; $st.ReadOnly = $true; $st.ScrollBars = 'Vertical'; $st.BorderStyle = 'None'; $st.TabStop = $false
$st.BackColor = [Drawing.SystemColors]::Control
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
        Status 'Menguji DNS, internet, dan semua server sekaligus ...'
        $dns = @(DnsLaptop)
        # semua sekaligus: [0] = internet tanpa DNS (1.1.1.1 lewat NAT hotspot), [1..] = alamat perantara tiap server
        $tcpHasil = TcpBanyak (@(, @('1.1.1.1', 443)) + @($Uji | ForEach-Object { , @("$($_[3])", [int]$_[1]) })) 3000
        # [0] = DNS yang dipakai laptop ini (www.google.com), [1..] = ke mana nama tiap server diarahkan
        $dnsHasil = DnsBanyak (@('www.google.com') + @($Uji | ForEach-Object { "$($_[0])" })) 3000
        $inetIp = $tcpHasil[0]
        $inetNama = [bool]$dnsHasil[0]
        $dnsHs = TanyaDnsHotspot 'www.google.com'               # DNS hotspot bila ditanya langsung
        $keadaan.Text += "     DNS laptop: $(if ($dns.Count) { $dns -join ', ' } else { '(kosong)' })     Internet: $(if ($inetIp) { 'jalur OK' } else { 'jalur GAGAL' }), nama situs $(if ($inetNama) { 'OK' } else { 'GAGAL' })"
        if (-not ($inetIp -and $inetNama)) { $keadaan.ForeColor = [Drawing.Color]::Firebrick }
        for ($i = 0; $i -lt $Uji.Count; $i++) {
            $u = $Uji[$i]
            $ke = $dnsHasil[$i + 1]
            $okAlias = $tcpHasil[$i + 1]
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
function IsiUlangTabel { Isi }
$PesanSesudahUbah = " Klik 'Cek koneksi' untuk menguji. (Browser khusus yang sudah terbuka: tutup lalu klik 'Buka browser' lagi.)"

# pengaman: proxy hotspot masih terpasang padahal laptop ini sudah tidak di hotspot -> kembalikan (tanpa ini internet di tempat lain mati)
$sudahDikembalikan = $false
if ((ProxyWindowsAktif) -and -not (IpHotspot)) { try { KembalikanProxyWindows; $sudahDikembalikan = $true } catch {} }
Keadaan; Isi
Status $(if ($sudahDikembalikan) { 'Laptop ini tidak tersambung ke hotspot - proxy internet hotspot dikembalikan otomatis. Memeriksa koneksi ...' } else { 'Memeriksa koneksi ...' })
$f.Add_Shown({ Cek; CekVersi })
[void]$f.ShowDialog()
if ($Perbarui) { exit 10 }
