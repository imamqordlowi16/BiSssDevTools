<#
  Hotspot_DevDb.ps1 - bagikan akses server Dev/DB (lewat WLAN-NON-CORP) ke perangkat yang menyambung
  ke Mobile Hotspot laptop ini.

  Kenapa bukan NAT: hotspot Windows hanya me-NAT lalu lintas yang keluar lewat koneksi yang dibagikan
  (internet/modem), dan NetNat hanya punya SATU alamat luar (terbukti 26-11: sesi ke DB disamarkan
  dengan IP modem 192.168.100.100 lalu dikirim lewat WLAN-NON-CORP -> tidak pernah dibalas).
  Jadi laptop ini jadi PERANTARA (netsh portproxy): perangkat hotspot menyambung ke
  192.168.137.<24x>:<port>, laptop ini menyambung ke server aslinya dengan alamatnya sendiri.

  Tiap server (HostDev di Data\jaringan-ip.json) dapat alamat perantara sendiri di adapter hotspot
  (192.168.137.240 + urutan) dengan PORT YANG SAMA -> perangkat teman cukup memetakan nama server ke
  alamat itu di file hosts-nya (connection string tidak berubah).

    Hotspot_DevDb.ps1 -Pasang [-OutDir <folder>]          (Administrator) pasang semua penerusan + firewall
    Hotspot_DevDb.ps1 -Cabut                               (Administrator) hapus semuanya
    Hotspot_DevDb.ps1 -Status                              JSON penerusan yang aktif
    Hotspot_DevDb.ps1 -BuatSkripTeman [-OutDir <folder>]   (tanpa admin) buat ulang skrip laptop teman
  -Pasang juga menulis <OutDir>\Hotspot_LaptopTeman.cmd (jendela pasang/hapus nama server di laptop teman).
  Penerusan lain (mis. buatan sendiri di 0.0.0.0) TIDAK disentuh - hanya alamat 192.168.137.x.
#>
param([switch]$Pasang, [switch]$Cabut, [switch]$Status, [switch]$BuatSkripTeman, [string]$OutDir = '')
$ErrorActionPreference = 'Continue'
$RuleGroup = 'ZeenIQ Hotspot DevDB'
$AliasBase = 240
. "$PSScriptRoot\_KonfigJaringan.ps1"
$K = Get-KonfigJaringan
if (-not $OutDir) { $OutDir = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\..\Data')) }

$admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)

# adapter hotspot = yang punya 192.168.137.1 (dibuat Windows saat hotspot menyala)
function Get-HotspotIf {
    Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue | Where-Object { $_.IPAddress -eq '192.168.137.1' } | Select-Object -First 1
}
function Get-Proxies {
    $list = @()
    foreach ($l in (netsh interface portproxy show v4tov4 2>$null)) {
        if ($l -match '^\s*(192\.168\.137\.\d+)\s+(\d+)\s+(\S+)\s+(\d+)\s*$') {
            $list += [pscustomobject]@{ Listen = $Matches[1]; ListenPort = [int]$Matches[2]; Connect = $Matches[3]; ConnectPort = [int]$Matches[4] }
        }
    }
    return $list
}
function Remove-All {
    foreach ($p in @(Get-Proxies)) {
        netsh interface portproxy delete v4tov4 listenaddress=$($p.Listen) listenport=$($p.ListenPort) | Out-Null
    }
    Get-NetFirewallRule -Group $RuleGroup -ErrorAction SilentlyContinue | Remove-NetFirewallRule -ErrorAction SilentlyContinue
    Get-NetFirewallRule -DisplayName 'ZeenIQ Hotspot DB uji' -ErrorAction SilentlyContinue | Remove-NetFirewallRule -ErrorAction SilentlyContinue
    Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue |
        Where-Object { $_.IPAddress -match '^192\.168\.137\.(\d+)$' -and [int]$Matches[1] -ge $AliasBase -and [int]$Matches[1] -lt 255 } |
        Remove-NetIPAddress -Confirm:$false -ErrorAction SilentlyContinue
}

# Alat untuk laptop teman: Hotspot_LaptopTeman.cmd (klik dua kali -> jendela, minta izin Administrator
# lewat prompt UAC Windows). Pasang/kembalikan nama server di file hosts + DNS 8.8.8.8, cek koneksi,
# dan pulihkan hosts 0 byte. Isinya dari Hotspot_LaptopTeman.template.cmd (__ENTRI__/__UJI__/__WAKTU__).
# Baris LAMA untuk nama yang sama dinonaktifkan sementara (26-11: "TCP connect to 10.239.19.130:80
# failed" sebelum memakai alamat perantara); "Kembalikan semula" memulihkannya.
function New-FriendScript([string[]]$entri) {
    New-Item -ItemType Directory -Path $OutDir -Force | Out-Null
    $path = Join-Path $OutDir 'Hotspot_LaptopTeman.cmd'
    $tpl = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'Hotspot_LaptopTeman.template.cmd'))
    $list = ($entri | ForEach-Object { "'$_'" }) -join ', '
    $uji = (@($K.HostDev | ForEach-Object { "@('$(@($_.Hostname)[0])', $([int]$_.Port), '$($_.Nama)')" }) -join ', ')
    $isi = $tpl.Replace('__ENTRI__', $list).Replace('__UJI__', $uji).Replace('__WAKTU__', (Get-Date -Format 'yyyy-MM-dd HH:mm'))
    $isi = ($isi -replace "`r?`n", "`r`n")   # .cmd butuh CRLF
    [IO.File]::WriteAllText($path, $isi, [Text.Encoding]::ASCII)
    # versi lama (.ps1 / .zip) diganti jendela .cmd ini
    foreach ($lama in 'Hotspot_LaptopTeman.ps1', 'Hotspot_LaptopTeman.zip', 'Pulihkan_Hosts_LaptopTeman.ps1') { Remove-Item (Join-Path $OutDir $lama) -ErrorAction SilentlyContinue }
    Copy-Item (Join-Path $PSScriptRoot 'Config_Proyek_LaptopTeman.cmd') $OutDir -Force -ErrorAction SilentlyContinue   # alat ganti IP -> nama server di config proyek
    New-FriendCmd $entri | Out-Null
    New-DualKoneksiCmd | Out-Null
    return $path
}

# Versi TANPA ADMIN untuk laptop teman yang tidak boleh mengubah file hosts (01-12: jadi JENDELA, sama
# seperti versi admin). Isinya dari Hotspot_LaptopTeman_TanpaAdmin.template.cmd (__ENTRI__/__UJI__/__WAKTU__).
# Tidak mengubah apa pun di laptop teman: cek ke mana nama server diarahkan + alamat perantara terjangkau,
# buka Edge/Chrome terpisah dengan --host-resolver-rules (web yang butuh nama asli tetap jalan), salin
# alamat perantara untuk DB/RDP, dan Perbarui (git) dari repo alat.git di laptop ini.
function New-FriendCmd([string[]]$entri) {
    $path = Join-Path $OutDir 'Hotspot_LaptopTeman_TanpaAdmin.cmd'
    $tpl = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'Hotspot_LaptopTeman_TanpaAdmin.template.cmd'))
    $portDb = 1521, 1433, 3306, 5432; $portLain = 3389, 22, 445   # RDP/SSH/SMB: bukan web
    # nama -> alamat perantara, hanya untuk nama yang benar-benar dipasang (ada di $entri)
    $aliasOf = @{}
    foreach ($e in $entri) { $a, $n = $e -split '\s+', 2; foreach ($x in @($n.Trim() -split '\s+')) { $aliasOf[$x.ToLower()] = $a } }
    $uji = @($K.HostDev | ForEach-Object {
        $n = @($_.Hostname)[0]; $a = $aliasOf[$n.ToLower()]
        if ($a) {
            $jenis = if ([int]$_.Port -in $portDb) { 'db' } elseif ([int]$_.Port -in $portLain) { 'lain' } else { 'web' }
            "@('$n', $([int]$_.Port), '$($_.Nama)', '$a', '$jenis')"
        } }) -join ",`r`n          "
    $list = ($entri | ForEach-Object { "'$_'" }) -join ', '
    $isi = $tpl.Replace('__ENTRI__', $list).Replace('__UJI__', $uji).Replace('__WAKTU__', (Get-Date -Format 'yyyy-MM-dd HH:mm'))
    $isi = ($isi -replace "`r?`n", "`r`n")   # .cmd butuh CRLF
    [IO.File]::WriteAllText($path, $isi, [Text.Encoding]::ASCII)
    return $path
}

# Alat DUAL KONEKSI tanpa admin (01-12, pengganti Relay_DB_TanpaAdmin.ps1): laptop teman di WLAN-NON-CORP +
# internet sendiri (Ethernet/modem). Jendela .cmd dari DualKoneksi_LaptopTeman_TanpaAdmin.template.cmd;
# daftar server dari HostDev jaringan-ip.json (__SERVER__), SSID & gateway cadangan dari konfigurasi yang sama.
# Tidak bergantung pada hotspot - selalu dibuat, juga saat belum ada penerusan aktif.
function New-DualKoneksiCmd {
    New-Item -ItemType Directory -Path $OutDir -Force | Out-Null
    $path = Join-Path $OutDir 'DualKoneksi_LaptopTeman_TanpaAdmin.cmd'
    $tpl = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'DualKoneksi_LaptopTeman_TanpaAdmin.template.cmd'))
    $portDb = 1521, 1433, 3306, 5432, 21050; $portLain = 3389, 22, 445
    $baris = @($K.HostDev | Where-Object { $_.IP -and $_.Port } | ForEach-Object {
        $nama = @($_.Hostname | Where-Object { $_ }) -join ' '
        if (-not $nama) { $nama = $_.IP }
        $jenis = if ([int]$_.Port -in $portDb) { 'db' } elseif ([int]$_.Port -in $portLain) { 'lain' } else { 'web' }
        "@('$(@($nama -split ' ')[0])', '$($_.IP)', $([int]$_.Port), '$($_.Nama)', '$jenis', '$nama')"
    })
    # satu entri saja -> koma di depan supaya tetap array berisi array
    $server = if ($baris.Count -eq 1) { ',' + $baris[0] } else { $baris -join ",`r`n          " }
    $isi = $tpl.Replace('__SERVER__', $server).Replace('__SSID__', "$($K.SsidNonCorp)").Replace('__GATEWAY__', "$($K.GatewayNonCorpCadangan)").Replace('__WAKTU__', (Get-Date -Format 'yyyy-MM-dd HH:mm'))
    $isi = ($isi -replace "`r?`n", "`r`n")
    [IO.File]::WriteAllText($path, $isi, [Text.Encoding]::ASCII)
    return $path
}

# ---- IIS/http.sys lokal vs port 80 di alamat perantara ----
# IIS (http.sys, PID 4) mendengarkan port 80 di SEMUA alamat -> 192.168.137.24x:80 dijawab IIS laptop
# ini, bukan diteruskan (26-11: laptop teman melihat halaman IIS laptop ini / 404). Solusi: daftar
# "iplisten" http.sys diisi semua alamat laptop KECUALI 192.168.137.x -> IIS tetap jalan di localhost,
# IP WLAN-NON-CORP, IP modem, dst.; alamat hotspot bebas untuk portproxy. Yang ditambahkan dicatat di
# file supaya -Cabut hanya menghapus milik skrip ini.
$IpListenFile = Join-Path $OutDir 'hotspot-iplisten.txt'
function Get-IpListen { @(netsh http show iplisten 2>$null | Where-Object { $_ -match '^\s+(\S+)\s*$' -and $_ -notmatch '[-:]{5}' } | ForEach-Object { $_.Trim() } | Where-Object { $_ -match '^[0-9a-fA-F:.]+$' }) }
function Restart-HttpSys {
    # menghentikan http.sys ikut menghentikan IIS & layanan HTTP lain; nyalakan lagi yang tadinya jalan
    $jalan = @(Get-Service W3SVC, WAS, iphlpsvc -ErrorAction SilentlyContinue | Where-Object Status -eq 'Running' | ForEach-Object Name)
    net stop http /y 2>&1 | Out-Null
    foreach ($s in @('WAS', 'W3SVC', 'iphlpsvc')) { if ($jalan -contains $s) { Start-Service $s -ErrorAction SilentlyContinue } }
}
function Set-IisAwayFromHotspot {
    if (-not (Get-Service W3SVC -ErrorAction SilentlyContinue)) { return }
    $ada = Get-IpListen
    $mau = @('127.0.0.1', '::1') + @(Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue |
        Where-Object { $_.IPAddress -notlike '192.168.137.*' -and $_.IPAddress -notlike '169.254.*' -and $_.IPAddress -ne '127.0.0.1' } |
        ForEach-Object IPAddress)
    $baru = @($mau | Where-Object { $ada -notcontains $_ } | Select-Object -Unique)
    if (-not $baru.Count) { return }
    foreach ($ip in $baru) { netsh http add iplisten ipaddress=$ip 2>&1 | Out-Null }
    Add-Content -Path $IpListenFile -Value $baru -Encoding ASCII
    Restart-HttpSys
    Write-Host "  [i] IIS laptop ini tidak lagi menjawab di alamat hotspot (tetap di: $($mau -join ', '))." -ForegroundColor DarkGray
}
function Undo-IisAwayFromHotspot {
    if (-not (Test-Path $IpListenFile)) { return }
    foreach ($ip in @(Get-Content $IpListenFile | Where-Object { $_ })) { netsh http delete iplisten ipaddress=$ip 2>&1 | Out-Null }
    Remove-Item $IpListenFile -ErrorAction SilentlyContinue
    Restart-HttpSys
    Write-Host '  [i] IIS laptop ini kembali mendengarkan di semua alamat.' -ForegroundColor DarkGray
}

# ---- penerusan LAMA di 0.0.0.0 (semua alamat) dengan port yang sama ----
# 26-11: aturan lama "0.0.0.0:1521 -> 10.161.10.135" merebut SEMUA sambungan 1521 (termasuk ke
# 192.168.137.241) -> DB teman mendarat di server yang salah (ORA-12514). Selama berbagi, aturan lama
# dengan port bentrok dinonaktifkan sementara, dicatat, dan dikembalikan persis oleh -Cabut.
$OldRulesFile = Join-Path $OutDir 'hotspot-portproxy-lama.txt'
function Get-WildcardProxies {
    $list = @()
    foreach ($l in (netsh interface portproxy show v4tov4 2>$null)) {
        if ($l -match '^\s*(0\.0\.0\.0|\*)\s+(\d+)\s+(\S+)\s+(\d+)\s*$') {
            $list += [pscustomobject]@{ Listen = $Matches[1]; ListenPort = [int]$Matches[2]; Connect = $Matches[3]; ConnectPort = [int]$Matches[4] }
        }
    }
    return $list
}
function Suspend-ConflictingOld([int[]]$ports) {
    $bentrok = @(Get-WildcardProxies | Where-Object { $ports -contains $_.ListenPort })
    foreach ($o in $bentrok) {
        Add-Content -Path $OldRulesFile -Value "$($o.Listen)|$($o.ListenPort)|$($o.Connect)|$($o.ConnectPort)" -Encoding ASCII
        netsh interface portproxy delete v4tov4 listenaddress=$($o.Listen) listenport=$($o.ListenPort) | Out-Null
        Write-Host "  [i] Penerusan lama $($o.Listen):$($o.ListenPort) -> $($o.Connect):$($o.ConnectPort) dinonaktifkan sementara (bentrok)." -ForegroundColor DarkGray
    }
}
function Restore-OldRules {
    if (-not (Test-Path $OldRulesFile)) { return }
    foreach ($l in @(Get-Content $OldRulesFile | Where-Object { $_ })) {
        $a, $p, $c, $cp = $l -split '\|'
        netsh interface portproxy add v4tov4 listenaddress=$a listenport=$p connectaddress=$c connectport=$cp | Out-Null
        Write-Host "  [i] Penerusan lama $($a):$p -> $($c):$cp dikembalikan." -ForegroundColor DarkGray
    }
    Remove-Item $OldRulesFile -ErrorAction SilentlyContinue
}

if ($Status) {
    $hs = Get-HotspotIf
    $px = @(Get-Proxies)
    [ordered]@{
        ok = $true; hotspot = [bool]$hs; count = $px.Count
        items = @($px | ForEach-Object {
            $c = $_; $h = $K.HostDev | Where-Object { $_.IP -eq $c.Connect -and [int]$_.Port -eq $c.ConnectPort } | Select-Object -First 1
            [ordered]@{ nama = "$($h.Nama)"; alias = $c.Listen; port = $c.ListenPort; server = "$($c.Connect):$($c.ConnectPort)" } })
    } | ConvertTo-Json -Compress -Depth 4
    exit 0
}

if ($BuatSkripTeman) {
    Write-Host "[OK] Alat dual koneksi: $(New-DualKoneksiCmd)"
    $e = @()
    foreach ($p in @(Get-Proxies)) {
        $h = $K.HostDev | Where-Object { $_.IP -eq $p.Connect -and [int]$_.Port -eq $p.ConnectPort } | Select-Object -First 1
        foreach ($n in @($h.Hostname)) { if ($n) { $e += "$($p.Listen)  $n" } }
    }
    $e = @($e | Select-Object -Unique)
    if (-not $e.Count) { Write-Host 'Belum ada penerusan aktif - klik Bagikan Dev/DB dulu.'; exit 2 }
    Write-Host "[OK] Skrip laptop teman: $(New-FriendScript $e)"
    exit 0
}

if (-not $admin) { Write-Host '[BERHENTI] Perlu Administrator (portproxy, firewall, alamat IP).' -ForegroundColor Red; exit 1 }

if ($Cabut) {
    Remove-All
    Restore-OldRules
    Undo-IisAwayFromHotspot
    Restart-Service iphlpsvc -Force -ErrorAction SilentlyContinue
    Write-Host "[OK] Penerusan Dev/DB untuk hotspot dihapus (portproxy, firewall '$RuleGroup', alamat perantara)." -ForegroundColor Green
    exit 0
}

if (-not $Pasang) { Write-Host 'Pakai -Pasang, -Cabut, -Status, atau -BuatSkripTeman.'; exit 1 }

$hs = Get-HotspotIf
if (-not $hs) { Write-Host '[BERHENTI] Hotspot belum menyala (tidak ada adapter 192.168.137.1). Nyalakan hotspot dulu.' -ForegroundColor Red; exit 2 }

# portproxy butuh layanan IP Helper
Set-Service iphlpsvc -StartupType Automatic -ErrorAction SilentlyContinue
Start-Service iphlpsvc -ErrorAction SilentlyContinue

Remove-All
Restore-OldRules   # pemasangan ulang: kembalikan dulu yang pernah dinonaktifkan, lalu nilai ulang
# server web (port 80/443) diteruskan -> pastikan IIS laptop ini tidak "merebut" alamat hotspot
if (@($K.HostDev | Where-Object { $_.Port -in 80, 443 }).Count) { Set-IisAwayFromHotspot }
$hosts = @($K.HostDev)
# Satu alamat perantara per IP UNIK (urutan kemunculan pertama) - server yang sama dengan port lain
# (mis. devbisssapp01 :80 dan :18020) memakai alamat yang sama. HARUS sama dengan
# HotspotDnsServer.BuildOverrides (C#), yang menjawab nama server dengan alamat ini.
$aliasOf = [ordered]@{}
foreach ($h in $hosts) { if (-not $aliasOf.Contains("$($h.IP)")) { $aliasOf["$($h.IP)"] = "192.168.137.$($AliasBase + $aliasOf.Count)" } }
Suspend-ConflictingOld @($hosts | ForEach-Object { [int]$_.Port } | Select-Object -Unique)
$baris = @()
foreach ($h in $hosts) {
    $alias = $aliasOf["$($h.IP)"]
    New-NetIPAddress -InterfaceIndex $hs.InterfaceIndex -IPAddress $alias -PrefixLength 24 -SkipAsSource $true -ErrorAction SilentlyContinue | Out-Null
    netsh interface portproxy add v4tov4 listenaddress=$alias listenport=$($h.Port) connectaddress=$($h.IP) connectport=$($h.Port) | Out-Null
    New-NetFirewallRule -DisplayName "ZeenIQ Hotspot DevDB - $($h.Nama)" -Group $RuleGroup -Direction Inbound -Protocol TCP `
        -LocalAddress $alias -LocalPort $h.Port -Action Allow -Profile Any -ErrorAction SilentlyContinue | Out-Null
    # uji: laptop ini bisa menjangkau server aslinya?
    $c = New-Object Net.Sockets.TcpClient; $ok = $false
    try { $ok = $c.ConnectAsync($h.IP, [int]$h.Port).Wait(3000) } catch {} finally { $c.Close() }
    Write-Host ("  [{0}] {1,-20} {2}:{3,-5} -> {4}:{5}" -f $(if ($ok) { 'OK' } else { '!!' }), $h.Nama, $alias, $h.Port, $h.IP, $h.Port) -ForegroundColor $(if ($ok) { 'Green' } else { 'Yellow' })
    foreach ($n in @($h.Hostname)) { if ($n) { $baris += "$alias  $n" } }
}
$baris = @($baris | Select-Object -Unique)
# halaman "Cek versi terbaru" alat laptop teman (HotspotToolServer di Dev Tools, 192.168.137.1:18765)
New-NetFirewallRule -DisplayName "ZeenIQ Hotspot DevDB - versi alat teman" -Group $RuleGroup -Direction Inbound -Protocol TCP `
    -LocalAddress 192.168.137.1 -LocalPort 18765 -Action Allow -Profile Any -ErrorAction SilentlyContinue | Out-Null

# Layanan portproxy (iphlpsvc) hanya mencoba bind saat aturan ditambahkan / saat start - alamat
# perantara yang masih "Tentative" (baru dibuat) gagal di-bind dan TIDAK dicoba lagi (26-11: tidak satu
# pun 192.168.137.24x LISTENING). Tunggu alamat siap, lalu start ulang layanan dan periksa.
for ($w = 0; $w -lt 20; $w++) {
    $belum = @(Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue | Where-Object { $_.IPAddress -like '192.168.137.2*' -and $_.AddressState -ne 'Preferred' })
    if (-not $belum.Count) { break }; Start-Sleep -Milliseconds 500
}
Restart-Service iphlpsvc -Force -ErrorAction SilentlyContinue
Start-Sleep -Seconds 2
$listen = @(netstat -ano -p tcp | Select-String 'LISTENING' | ForEach-Object { ($_.Line.Trim() -split '\s+')[1] })
$gagal = @()
foreach ($h in $hosts) {
    $alias = $aliasOf["$($h.IP)"]
    if ($listen -notcontains "$($alias):$($h.Port)") { $gagal += "$($h.Nama) ($($alias):$($h.Port))" }
}

$teman = New-FriendScript $baris
Write-Host ""
if ($gagal.Count) { Write-Host "[!] Belum aktif mendengarkan: $($gagal -join ', ') - port itu dipakai program lain di laptop ini." -ForegroundColor Yellow }
Write-Host "[OK] $($hosts.Count - $gagal.Count)/$($hosts.Count) server Dev/DB aktif dibagikan ke perangkat hotspot." -ForegroundColor Green
Write-Host "     Untuk laptop teman: salin lalu klik dua kali $teman" -ForegroundColor Cyan
