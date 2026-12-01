@echo off
title ZeenIQ - Dual Koneksi tanpa admin (WLAN-NON-CORP + internet)
echo Membuka jendela "Dual Koneksi" - tidak perlu Administrator.
echo Jendela hitam ini tertutup sendiri saat jendela aplikasinya ditutup (relay ikut berhenti).
powershell -NoProfile -ExecutionPolicy Bypass -STA -Command "$Self='%~f0'; $t=[IO.File]::ReadAllText($Self); $m='#=='+'GUI=='+'#'; iex $t.Substring($t.IndexOf($m))" & if errorlevel 10 ((if not exist "%USERPROFILE%\ZeenIQ-AlatTeman" mkdir "%USERPROFILE%\ZeenIQ-AlatTeman") & curl.exe -s -f -m 60 -o "%TEMP%\ZeenIQ-DualKoneksi-baru.cmd" "http://192.168.137.1:18765/unduh/DualKoneksi_LaptopTeman_TanpaAdmin.cmd" && copy /y "%TEMP%\ZeenIQ-DualKoneksi-baru.cmd" "%USERPROFILE%\ZeenIQ-AlatTeman\DualKoneksi_LaptopTeman_TanpaAdmin.cmd" >nul && start "" "%USERPROFILE%\ZeenIQ-AlatTeman\DualKoneksi_LaptopTeman_TanpaAdmin.cmd" || (echo Gagal mengambil versi terbaru - pembaruan hanya bisa saat tersambung ke hotspot pemilik alat. & pause)) & exit /b
exit /b
:: Baris powershell di atas SENGAJA satu baris sampai "exit /b" (Perbarui = kode keluar 10, file ini bisa
:: ditimpa saat sedang berjalan - cmd tidak boleh membaca baris berikutnya dari file yang sudah berganti).

#==GUI==#
# DualKoneksi_LaptopTeman_TanpaAdmin.cmd - dibuat ZeenIQ Dev Tools __WAKTU__ (pengganti Relay_DB_TanpaAdmin.ps1).
# Untuk laptop TANPA hak Administrator yang tersambung ke DUA jaringan: Wi-Fi WLAN-NON-CORP (server Dev/DB 10.x)
# dan internet (Ethernet / modem / Wi-Fi lain). Rute Windows TIDAK diubah (tanpa admin tidak bisa):
#  - koneksi ke Dev/DB dibuat dari IP Wi-Fi WLAN-NON-CORP (strong host model -> keluar lewat Wi-Fi),
#    lewat relay 127.0.0.1:<port> (DB/RDP) atau proxy SOCKS 127.0.0.1:1080 (DBeaver/SQL Developer, nama asli);
#  - browser Dev/DB: hanya nama Dev/DB yang lewat SOCKS (PAC), situs lain tetap lewat internet biasa.
# Daftar server dari jaringan-ip.json di laptop pemilik alat (tidak ada IP yang ditulis manual di sini).
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
[Windows.Forms.Application]::EnableVisualStyles()

# @(nama, ip, port, label, jenis web|db|lain, 'semua nama dipisah spasi')
$Server = @(__SERVER__)
$Ssid = '__SSID__'
$GatewayCadangan = '__GATEWAY__'
$SocksPort = 1080
$NamaFile = 'DualKoneksi_LaptopTeman_TanpaAdmin.cmd'
$Halaman = 'http://192.168.137.1:18765/'
$Curl = Join-Path $env:SystemRoot 'System32\curl.exe'
$Perbarui = $false

Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Collections.Concurrent;
using System.Text;
using System.Net;
using System.Net.Sockets;
using System.Threading.Tasks;

public static class ZeenDual {
    static readonly List<TcpListener> listeners = new List<TcpListener>();
    static readonly Dictionary<string, string> names = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
    public static readonly ConcurrentQueue<string> Log = new ConcurrentQueue<string>();
    public static volatile string Source = "";

    static void Tulis(string s) { Log.Enqueue(DateTime.Now.ToString("HH:mm:ss") + "  " + s); }

    public static void SetNames(string[] map) {
        lock (names) { names.Clear(); foreach (var e in map) { var kv = e.Split('='); if (kv.Length == 2) names[kv[0].Trim()] = kv[1].Trim(); } }
    }

    static TcpListener Listen(int port) {
        var l = new TcpListener(IPAddress.Loopback, port);
        l.ExclusiveAddressUse = true;
        l.Start();
        lock (listeners) listeners.Add(l);
        return l;
    }

    // coba port yang sama dengan server, lalu 20000+port, lalu port bebas mana pun; kembalikan port yang dipakai
    public static int StartRelay(int preferred, string dstIp, int dstPort) {
        TcpListener l = null;
        foreach (var p in new int[] { preferred, 20000 + preferred, 0 }) {
            if (p > 65535) continue;
            try { l = Listen(p); break; } catch { }
        }
        if (l == null) return -1;
        var port = ((IPEndPoint)l.LocalEndpoint).Port;
        Accept(l, delegate(TcpClient c) { return Relay(c, dstIp, dstPort, port); });
        return port;
    }

    public static int StartSocks(int preferred) {
        TcpListener l = null;
        foreach (var p in new int[] { preferred, 20000 + preferred, 0 }) {
            try { l = Listen(p); break; } catch { }
        }
        if (l == null) return -1;
        Accept(l, Socks);
        return ((IPEndPoint)l.LocalEndpoint).Port;
    }

    public static void StopAll() {
        lock (listeners) { foreach (var l in listeners) { try { l.Stop(); } catch { } } listeners.Clear(); }
    }

    static void Accept(TcpListener l, Func<TcpClient, Task> handler) {
        Task.Run(async () => {
            while (true) {
                TcpClient c;
                try { c = await l.AcceptTcpClientAsync(); } catch { return; }   // listener dihentikan
                var ignored = handler(c);
            }
        });
    }

    static TcpClient Keluar() {
        // ikat ke IP Wi-Fi WLAN-NON-CORP -> Windows mengirim lewat interface Wi-Fi
        return new TcpClient(new IPEndPoint(IPAddress.Parse(Source), 0));
    }

    public static bool Test(string ip, int port, int ms) {
        try {
            using (var c = Keluar()) {
                var t = c.ConnectAsync(ip, port);
                return t.Wait(ms) && c.Connected;
            }
        } catch { return false; }
    }

    // versi tanpa menunggu (01-12): semua server diuji bersamaan, jendela tidak membeku
    public static async Task<bool> TestAsync(string ip, int port, int ms) {
        try {
            using (var c = Keluar()) {
                var t = c.ConnectAsync(ip, port);
                var w = await Task.WhenAny(t, Task.Delay(ms)).ConfigureAwait(false);
                return w == t && !t.IsFaulted && c.Connected;
            }
        } catch { return false; }
    }

    static async Task Pipa(TcpClient a, TcpClient b) {
        a.NoDelay = true; b.NoDelay = true;
        var sa = a.GetStream(); var sb = b.GetStream();
        var up = sa.CopyToAsync(sb).ContinueWith(t => { try { b.Client.Shutdown(SocketShutdown.Send); } catch { } });
        var down = sb.CopyToAsync(sa).ContinueWith(t => { try { a.Client.Shutdown(SocketShutdown.Send); } catch { } });
        await Task.WhenAll(up, down);
    }

    static async Task Relay(TcpClient client, string dstIp, int dstPort, int listenPort) {
        TcpClient server = null;
        try {
            server = Keluar();
            await server.ConnectAsync(dstIp, dstPort);
            Tulis(string.Format("[+] 127.0.0.1:{0} -> {1}:{2}", listenPort, dstIp, dstPort));
            await Pipa(client, server);
        } catch (Exception e) {
            Tulis(string.Format("[!] 127.0.0.1:{0} -> {1}:{2} gagal: {3}", listenPort, dstIp, dstPort, e.Message));
        } finally { client.Close(); if (server != null) server.Close(); }
    }

    static async Task<byte[]> Baca(NetworkStream s, int n) {
        var buf = new byte[n]; int off = 0;
        while (off < n) { int r = await s.ReadAsync(buf, off, n - off); if (r == 0) throw new Exception("koneksi ditutup klien"); off += r; }
        return buf;
    }
    static async Task<string> BacaNol(NetworkStream s) {
        var sb = new StringBuilder();
        while (true) { var b = (await Baca(s, 1))[0]; if (b == 0) return sb.ToString(); sb.Append((char)b); }
    }

    public static string Resolve(string host) {
        IPAddress ip;
        if (IPAddress.TryParse(host, out ip)) return ip.ToString();
        string m;
        lock (names) {
            if (names.TryGetValue(host, out m)) return m;
            var pendek = host.Split('.')[0];
            if (host.EndsWith(".corp.bi.go.id", StringComparison.OrdinalIgnoreCase) && names.TryGetValue(pendek, out m)) return m;
        }
        var calon = new List<string> { host };
        if (host.IndexOf('.') < 0) calon.Insert(0, host + ".corp.bi.go.id");
        foreach (var h in calon) {
            try { foreach (var a in Dns.GetHostAddresses(h)) if (a.AddressFamily == AddressFamily.InterNetwork) return a.ToString(); } catch { }
        }
        throw new Exception("nama '" + host + "' tidak dikenal");
    }

    static async Task Socks(TcpClient client) {
        TcpClient server = null; string target = "?";
        try {
            var a = client.GetStream();
            int ver = (await Baca(a, 1))[0];
            string host; int port; bool v5 = ver == 5;
            if (v5) {
                int n = (await Baca(a, 1))[0]; await Baca(a, n);
                await a.WriteAsync(new byte[] { 5, 0 }, 0, 2);
                var req = await Baca(a, 4);
                if (req[1] != 1) { await a.WriteAsync(new byte[] { 5, 7, 0, 1, 0, 0, 0, 0, 0, 0 }, 0, 10); return; }
                if (req[3] == 1) host = new IPAddress(await Baca(a, 4)).ToString();
                else if (req[3] == 3) host = Encoding.ASCII.GetString(await Baca(a, (await Baca(a, 1))[0]));
                else if (req[3] == 4) host = new IPAddress(await Baca(a, 16)).ToString();
                else return;
                var p = await Baca(a, 2); port = (p[0] << 8) | p[1];
            } else if (ver == 4) {
                var hdr = await Baca(a, 7);
                port = (hdr[1] << 8) | hdr[2];
                await BacaNol(a);
                if (hdr[3] == 0 && hdr[4] == 0 && hdr[5] == 0 && hdr[6] != 0) host = await BacaNol(a);
                else host = new IPAddress(new byte[] { hdr[3], hdr[4], hdr[5], hdr[6] }).ToString();
                if (hdr[0] != 1) { await a.WriteAsync(new byte[] { 0, 91, 0, 0, 0, 0, 0, 0 }, 0, 8); return; }
            } else return;

            target = host + ":" + port;
            Exception err = null;
            try {
                var ip = Resolve(host);
                if (ip != host) target += " (" + ip + ")";
                server = Keluar();
                await server.ConnectAsync(IPAddress.Parse(ip), port);
            } catch (Exception e) { err = e; }
            if (err != null) {
                if (v5) await a.WriteAsync(new byte[] { 5, 5, 0, 1, 0, 0, 0, 0, 0, 0 }, 0, 10);
                else await a.WriteAsync(new byte[] { 0, 91, 0, 0, 0, 0, 0, 0 }, 0, 8);
                throw err;
            }
            if (v5) await a.WriteAsync(new byte[] { 5, 0, 0, 1, 0, 0, 0, 0, 0, 0 }, 0, 10);
            else await a.WriteAsync(new byte[] { 0, 90, 0, 0, 0, 0, 0, 0 }, 0, 8);
            Tulis("[+] SOCKS -> " + target);
            await Pipa(client, server);
        } catch (Exception e) {
            Tulis("[!] SOCKS -> " + target + " gagal: " + e.Message);
        } finally { client.Close(); if (server != null) server.Close(); }
    }
}
'@

# ---------- daftar server: bawaan + ubahan pengguna (01-12: IP & port bisa diubah) ----------
# Ubahan disimpan per pengguna di %LOCALAPPDATA%\ZeenIQ-DualKoneksi-Server.json sebagai SELISIH dari bawaan
# (Ubah / Hapus / Tambah) - jadi server baru dari versi alat berikutnya tetap muncul, ubahan tidak hilang.
$AturFile = Join-Path $env:LOCALAPPDATA 'ZeenIQ-DualKoneksi-Server.json'
function Bawaan {
    @(foreach ($s in $Server) { [pscustomobject]@{ Label = $s[3]; Nama = $s[0]; IP = $s[1]; Port = [int]$s[2]; Jenis = $s[4]; Hosts = $s[5]; Lokal = 0; Asal = 'bawaan' } })
}
function MuatDaftar {
    $d = @(Bawaan)
    if (Test-Path -LiteralPath $AturFile) {
        try {
            $a = Get-Content -LiteralPath $AturFile -Raw | ConvertFrom-Json
            foreach ($x in @($a.Ubah)) {
                if (-not $x) { continue }
                $r = $d | Where-Object Label -eq $x.Label | Select-Object -First 1
                if ($r) { $r.IP = "$($x.IP)"; $r.Port = [int]$x.Port; $r.Lokal = [int]$x.Lokal; $r.Hosts = "$($x.Hosts)"; $r.Nama = @("$($x.Hosts)" -split ' ')[0]; $r.Jenis = "$($x.Jenis)"; $r.Asal = 'diubah' }
            }
            $hapus = @($a.Hapus | Where-Object { $_ })
            $d = @($d | Where-Object { $hapus -notcontains $_.Label })
            foreach ($x in @($a.Tambah)) {
                if (-not $x) { continue }
                $d += [pscustomobject]@{ Label = "$($x.Label)"; Nama = @("$($x.Hosts)" -split ' ')[0]; IP = "$($x.IP)"; Port = [int]$x.Port; Jenis = "$($x.Jenis)"; Hosts = "$($x.Hosts)"; Lokal = [int]$x.Lokal; Asal = 'tambahan' }
            }
        } catch {}
    }
    $d
}
function SimpanDaftar {
    $b = @(Bawaan); $ubah = @(); $tambah = @()
    foreach ($r in $script:Daftar) {
        $o = $b | Where-Object Label -eq $r.Label | Select-Object -First 1
        $rec = [ordered]@{ Label = $r.Label; IP = $r.IP; Port = $r.Port; Lokal = $r.Lokal; Hosts = $r.Hosts; Jenis = $r.Jenis }
        if ($r.Asal -eq 'tambahan' -or -not $o) { $tambah += $rec }
        elseif ($o.IP -ne $r.IP -or $o.Port -ne $r.Port -or $r.Lokal -ne 0 -or $o.Hosts -ne $r.Hosts -or $o.Jenis -ne $r.Jenis) { $ubah += $rec }
    }
    $ada = @($script:Daftar | ForEach-Object Label)
    $hapus = @($b | Where-Object { $ada -notcontains $_.Label } | ForEach-Object Label)
    if (-not ($ubah.Count + $tambah.Count + $hapus.Count)) { Remove-Item -LiteralPath $AturFile -ErrorAction SilentlyContinue; return }
    [ordered]@{ Ubah = $ubah; Hapus = $hapus; Tambah = $tambah } | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $AturFile -Encoding UTF8
}
$script:Daftar = @(MuatDaftar)

# ---------- deteksi jaringan (tanpa admin) ----------
function UInt([string]$ip) { $b = ([ipaddress]$ip).GetAddressBytes(); [array]::Reverse($b); [BitConverter]::ToUInt32($b, 0) }
function SatuSubnet([string]$a, [string]$b, [int]$len) {
    $m = [uint32](([uint64]4294967295 -shl (32 - $len)) -band [uint64]4294967295)
    ((UInt $a) -band $m) -eq ((UInt $b) -band $m)
}
# alamat IPv4 semua adapter yang menyala - lewat .NET (01-12: Get-NetIPAddress / Find-NetRoute pertama kali
# butuh ~2 detik untuk memuat modul CIM -> jendela lambat muncul)
function AlamatIPv4 {
    foreach ($n in [Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces()) {
        if ($n.OperationalStatus -ne 'Up' -or "$($n.NetworkInterfaceType)" -eq 'Loopback') { continue }
        foreach ($a in $n.GetIPProperties().UnicastAddresses) {
            if ($a.Address.AddressFamily -ne 'InterNetwork') { continue }
            [pscustomobject]@{ IPAddress = "$($a.Address)"; PrefixLength = [int]$a.PrefixLength; InterfaceAlias = $n.Name }
        }
    }
}
# adapter Wi-Fi yang tersambung ke SSID WLAN-NON-CORP (netsh wlan tidak butuh admin); cadangan: subnet gateway
function WifiNonCorp {
    $nama = $null; $cur = $null
    foreach ($l in @(netsh wlan show interfaces 2>$null)) {
        if ("$l" -match '^\s*(Name|Nama)\s*:\s*(.+?)\s*$') { $cur = $Matches[2] }
        elseif ("$l" -match '^\s*SSID\s*:\s*(.+?)\s*$' -and $cur -and $Matches[1] -eq $Ssid) { $nama = $cur }
    }
    $alamat = @(AlamatIPv4 | Where-Object { $_.IPAddress -notlike '169.254.*' -and $_.IPAddress -ne '127.0.0.1' })
    $ip = if ($nama) { $alamat | Where-Object InterfaceAlias -eq $nama | Select-Object -First 1 } else { $null }
    if (-not $ip -and $GatewayCadangan) { $ip = $alamat | Where-Object { $_.PrefixLength -gt 0 -and (SatuSubnet $GatewayCadangan $_.IPAddress $_.PrefixLength) } | Select-Object -First 1 }
    if ($ip) { [pscustomobject]@{ Alias = $ip.InterfaceAlias; IP = $ip.IPAddress } } else { $null }
}
# jalur internet: alamat sumber yang dipilih Windows untuk 8.8.8.8 (UDP "connect" tidak mengirim paket apa pun)
function JalurInternet {
    try {
        $u = New-Object Net.Sockets.UdpClient; $u.Connect('8.8.8.8', 53); $src = "$($u.Client.LocalEndPoint.Address)"; $u.Close()
        "$((AlamatIPv4 | Where-Object IPAddress -eq $src | Select-Object -First 1).InterfaceAlias)"
    } catch { '' }
}
# menunggu tugas tanpa membekukan jendela (01-12: dulu .Wait() satu per satu -> "Not Responding")
function TungguTugas($tugas, [int]$ms) {
    $sw = [Diagnostics.Stopwatch]::StartNew()
    while ($sw.ElapsedMilliseconds -lt $ms) {
        if (-not @($tugas | Where-Object { $_ -and -not $_.IsCompleted }).Count) { break }
        [Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 25
    }
}
function Tcp([string]$ip, [int]$port, [int]$ms = 2500) {
    $c = New-Object Net.Sockets.TcpClient
    try { $t = $c.ConnectAsync($ip, $port); TungguTugas @($t) $ms; return ($t.Status -eq 'RanToCompletion' -and $c.Connected) } catch { return $false } finally { $c.Close() }
}
function CariBrowser {
    foreach ($p in "${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe", "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe",
                   "$env:ProgramFiles\Google\Chrome\Application\chrome.exe", "$env:LOCALAPPDATA\Google\Chrome\Application\chrome.exe") {
        if ($p -and (Test-Path -LiteralPath $p)) { return $p }
    }
    $null
}
function Url($r) { $sk = if ($r.Port -eq 443) { 'https' } else { 'http' }; if ($r.Port -in 80, 443) { "${sk}://$($r.Nama)" } else { "${sk}://$($r.Nama):$($r.Port)" } }

# ---------- jendela ----------
$f = New-Object Windows.Forms.Form
$f.Text = 'ZeenIQ - Dual Koneksi tanpa admin (WLAN-NON-CORP + internet)'
$f.Size = New-Object Drawing.Size(980, 660); $f.MinimumSize = New-Object Drawing.Size(800, 500)
$f.StartPosition = 'CenterScreen'; $f.Font = New-Object Drawing.Font('Segoe UI', 9)
# layar kecil: jendela tidak lebih besar dari layar, isi bisa digulir (01-12)
$f.AutoScroll = $true; $f.AutoScrollMinSize = New-Object Drawing.Size(956, 614)
$wa = [Windows.Forms.Screen]::PrimaryScreen.WorkingArea
if ($f.Width -gt $wa.Width) { $f.Width = $wa.Width }; if ($f.Height -gt $wa.Height) { $f.Height = $wa.Height }
$f.MinimumSize = New-Object Drawing.Size(560, 380)

$info = New-Object Windows.Forms.Label
$info.Text = "Wi-Fi ke $Ssid + internet tetap tersambung (Ethernet / modem). Tanpa Administrator. Web: 'Buka browser Dev/DB'. Database / RDP: pilih baris > 'Salin alamat' " +
             "(atau proxy SOCKS di DBeaver / SQL Developer). IP / port salah: 'Atur server...' atau klik kanan. Versi __WAKTU__."
$info.SetBounds(12, 8, 940, 36); $info.Anchor = 'Top,Left,Right'
$f.Controls.Add($info)

$keadaan = New-Object Windows.Forms.Label
$keadaan.SetBounds(12, 48, 940, 22); $keadaan.Anchor = 'Top,Left,Right'
$keadaan.Font = New-Object Drawing.Font('Segoe UI', 9, [Drawing.FontStyle]::Bold)
$f.Controls.Add($keadaan)

$lv = New-Object Windows.Forms.ListView
$lv.View = 'Details'; $lv.FullRowSelect = $true; $lv.GridLines = $true; $lv.MultiSelect = $false; $lv.HideSelection = $false
$lv.SetBounds(12, 74, 940, 300); $lv.Anchor = 'Top,Bottom,Left,Right'
[void]$lv.Columns.Add('Status', 80); [void]$lv.Columns.Add('Server', 250); [void]$lv.Columns.Add('IP server', 150)
[void]$lv.Columns.Add('Pakai alamat', 150); [void]$lv.Columns.Add('Keterangan', 290)
$f.Controls.Add($lv)

$y = 382
$btnCek   = New-Object Windows.Forms.Button; $btnCek.Text   = 'Cek koneksi';          $btnCek.SetBounds(12, $y, 100, 32)
$btnWeb   = New-Object Windows.Forms.Button; $btnWeb.Text   = 'Buka browser Dev/DB';  $btnWeb.SetBounds(120, $y, 160, 32)
$btnSalin = New-Object Windows.Forms.Button; $btnSalin.Text = 'Salin alamat';         $btnSalin.SetBounds(288, $y, 105, 32)
$btnAtur  = New-Object Windows.Forms.Button; $btnAtur.Text  = 'Atur server...';       $btnAtur.SetBounds(401, $y, 115, 32)
$btnUlang = New-Object Windows.Forms.Button; $btnUlang.Text = 'Mulai ulang relay';    $btnUlang.SetBounds(524, $y, 130, 32)
$btnVersi = New-Object Windows.Forms.Button; $btnVersi.Text = 'Perbarui';             $btnVersi.SetBounds(752, $y, 200, 32)
foreach ($b in $btnCek, $btnWeb, $btnSalin, $btnAtur, $btnUlang) { $b.Anchor = 'Bottom,Left' }
$btnVersi.Anchor = 'Bottom,Right'
$btnWeb.Font = New-Object Drawing.Font('Segoe UI', 9, [Drawing.FontStyle]::Bold)
$f.Controls.AddRange(@($btnCek, $btnWeb, $btnSalin, $btnAtur, $btnUlang, $btnVersi))

# status = kotak teks hanya-baca yang bisa digulir (01-12: pesan panjang dulu terpotong)
$st = New-Object Windows.Forms.TextBox
$st.Multiline = $true; $st.ReadOnly = $true; $st.ScrollBars = 'Vertical'; $st.BorderStyle = 'None'; $st.TabStop = $false
$st.BackColor = [Drawing.SystemColors]::Control
$st.SetBounds(12, 420, 940, 52); $st.Anchor = 'Bottom,Left,Right'
$f.Controls.Add($st)

$log = New-Object Windows.Forms.TextBox
$log.Multiline = $true; $log.ReadOnly = $true; $log.ScrollBars = 'Vertical'; $log.WordWrap = $false
$log.Font = New-Object Drawing.Font('Consolas', 8.5)
$log.SetBounds(12, 476, 940, 136); $log.Anchor = 'Bottom,Left,Right'
$f.Controls.Add($log)

function Status([string]$s, [string]$warna = 'Black') { $st.Text = $s; $st.ForeColor = [Drawing.Color]::FromName($warna); [Windows.Forms.Application]::DoEvents() }
function Sibuk([bool]$on) {
    foreach ($b in $btnCek, $btnWeb, $btnSalin, $btnAtur, $btnUlang, $btnVersi) { $b.Enabled = -not $on }
    $f.Cursor = if ($on) { [Windows.Forms.Cursors]::WaitCursor } else { [Windows.Forms.Cursors]::Default }
    [Windows.Forms.Application]::DoEvents()
}
function Catat([string]$s) { $log.AppendText("$(Get-Date -Format HH:mm:ss)  $s`r`n") }

# ---------- relay ----------
$script:Port = @{}      # indeks baris -> port lokal yang benar-benar dipakai
$script:SocksAktif = 0
$script:Wifi = $null
function Pakai($i) {
    $r = $script:Daftar[$i]
    if ($r.Jenis -eq 'web') { 'browser Dev/DB' } elseif ($script:Port.ContainsKey($i)) { "127.0.0.1:$($script:Port[$i])" } else { '-' }
}
function IsiTabel($status, $ket, $warna) {
    $pilih = if ($lv.SelectedItems.Count) { $lv.SelectedItems[0].Tag } else { -1 }
    $lv.BeginUpdate(); $lv.Items.Clear()
    for ($i = 0; $i -lt $script:Daftar.Count; $i++) {
        $r = $script:Daftar[$i]
        $it = New-Object Windows.Forms.ListViewItem($(if ($status) { $status[$i] } else { '-' }))
        $tanda = switch ($r.Asal) { 'diubah' { '  [diubah]' } 'tambahan' { '  [tambahan]' } default { '' } }
        foreach ($x in "$($r.Nama):$($r.Port)  ($($r.Label))$tanda", $r.IP, (Pakai $i), $(if ($ket) { $ket[$i] } else { '' })) { [void]$it.SubItems.Add($x) }
        $it.Tag = $i
        $it.ForeColor = [Drawing.Color]::FromName($(if ($warna) { $warna[$i] } else { 'DimGray' }))
        if ($i -eq $pilih) { $it.Selected = $true }
        [void]$lv.Items.Add($it)
    }
    $lv.EndUpdate()
}
# port lokal: pilihan pengguna, atau sama dengan port server; bila bentrok dengan server lain naik +1
# (1521, 1522, 1523 ... - tetap sama tiap dibuka, tidak acak). RDP/SSH/SMB mulai dari 20000+port.
function MulaiRelay {
    [ZeenDual]::StopAll(); $script:Port = @{}; $script:SocksAktif = 0
    $script:Wifi = WifiNonCorp
    if (-not $script:Wifi) { return $false }
    [ZeenDual]::Source = $script:Wifi.IP
    [ZeenDual]::SetNames([string[]]@(foreach ($r in $script:Daftar) { foreach ($n in @($r.Hosts -split ' ')) { if ($n) { "$n=$($r.IP)" } } }))
    $dipakai = @{}; $sama = @{}
    for ($i = 0; $i -lt $script:Daftar.Count; $i++) {
        $r = $script:Daftar[$i]
        if ($r.Jenis -eq 'web') { continue }
        $k = "$($r.IP):$($r.Port)"
        if ($sama.ContainsKey($k)) { $script:Port[$i] = $sama[$k]; continue }   # ip:port sama cukup satu relay
        $p = if ($r.Lokal -gt 0) { $r.Lokal } elseif ($r.Jenis -eq 'lain') { 20000 + $r.Port } else { $r.Port }
        if ($r.Lokal -le 0) { while ($dipakai.ContainsKey($p)) { $p++ } }
        $nyata = [ZeenDual]::StartRelay($p, $r.IP, $r.Port)
        if ($nyata -gt 0) {
            $script:Port[$i] = $nyata; $sama[$k] = $nyata; $dipakai[$nyata] = 1
            if ($r.Lokal -gt 0 -and $nyata -ne $r.Lokal) { Catat "Port lokal $($r.Lokal) untuk $($r.Nama) sudah dipakai program lain - memakai $nyata." }
        }
    }
    $script:SocksAktif = [ZeenDual]::StartSocks($SocksPort)
    $true
}
function MulaiRelayJikaPerlu {
    $w = WifiNonCorp
    if (-not $w) { $script:Wifi = $null; [ZeenDual]::StopAll(); $script:Port = @{}; $script:SocksAktif = 0; return $false }
    if (-not $script:Wifi -or $script:Wifi.IP -ne $w.IP -or $script:SocksAktif -le 0) { return (MulaiRelay) }
    $true
}
function Keadaan {
    $w = $script:Wifi
    $inet = JalurInternet
    $keadaan.Text = "Wi-Fi ${Ssid}: $(if ($w) { "$($w.Alias) ($($w.IP))" } else { 'TIDAK tersambung' })     Internet lewat: $(if ($inet) { $inet } else { '?' })" +
                    $(if ($script:SocksAktif -gt 0) { "     SOCKS: 127.0.0.1:$($script:SocksAktif)" } else { '' })
    $keadaan.ForeColor = if ($w) { [Drawing.Color]::DarkGreen } else { [Drawing.Color]::Firebrick }
}

function Cek {
    Sibuk $true
    try {
        if (-not (MulaiRelayJikaPerlu)) {
            Keadaan; IsiTabel $null $null $null
            Status "Wi-Fi $Ssid belum tersambung. Sambungkan Wi-Fi ke $Ssid (internet tetap lewat Ethernet / modem), lalu klik 'Mulai ulang relay'." 'Firebrick'
            return
        }
        Keadaan; IsiTabel $null $null $null
        $status = @(); $ket = @(); $warna = @(); $gagal = 0
        Status "Menguji semua server sekaligus lewat Wi-Fi ..."
        $tugas = @($script:Daftar | ForEach-Object { [ZeenDual]::TestAsync($_.IP, [int]$_.Port, 3000) })
        TungguTugas $tugas 3500
        for ($i = 0; $i -lt $script:Daftar.Count; $i++) {
            $r = $script:Daftar[$i]
            if ($tugas[$i].Status -eq 'RanToCompletion' -and $tugas[$i].Result) {
                $status += 'OK'; $warna += 'DarkGreen'
                $ket += $(if ($r.Jenis -eq 'web') { 'buka di browser Dev/DB' } elseif ($script:Port.ContainsKey($i)) { 'pakai alamat ini di aplikasi' } else { 'relay gagal dibuka - pakai SOCKS' })
            } else { $gagal++; $status += 'GAGAL'; $warna += 'Firebrick'; $ket += 'tidak menjawab lewat Wi-Fi - cek IP / port (Atur server)' }
        }
        IsiTabel $status $ket $warna
        $inet = JalurInternet
        $catatanInet = if ($inet -and $inet -eq $script:Wifi.Alias) { " Catatan: internet laptop ini sekarang juga lewat Wi-Fi $Ssid - sambungkan Ethernet / modem bila internetnya lambat atau terblokir." } else { '' }
        if (-not $gagal) { Status ("Semua server Dev/DB bisa dijangkau lewat Wi-Fi $Ssid." + $catatanInet) 'DarkGreen' }
        elseif ($gagal -lt $script:Daftar.Count) { Status ("$gagal server tidak menjawab lewat Wi-Fi - servernya mati, tidak dibuka untuk $Ssid, atau IP / port-nya salah (klik kanan > Ubah IP / port)." + $catatanInet) 'DarkOrange' }
        else { Status ("Tidak ada server yang menjawab lewat Wi-Fi. Pastikan $Ssid sudah lolos portal (buka browser sekali) dan aTrust/VPN tidak menyala." + $catatanInet) 'Firebrick' }
    } finally { Sibuk $false }
}

# ---------- browser Dev/DB: PAC -> hanya nama Dev/DB / 10.x lewat SOCKS, sisanya langsung ----------
function BukaWeb([string]$url) {
    $b = CariBrowser
    if (-not $b) { Status 'Edge/Chrome tidak ditemukan.' 'Firebrick'; return }
    if (-not (MulaiRelayJikaPerlu) -or $script:SocksAktif -le 0) { Status "Wi-Fi $Ssid belum tersambung - browser Dev/DB belum bisa dipakai." 'Firebrick'; return }
    $nama = @($script:Daftar | ForEach-Object { @($_.Hosts -split ' ') } | Where-Object { $_ } | ForEach-Object { '"' + $_.ToLower() + '":1' }) -join ','
    $ipDaftar = @($script:Daftar | ForEach-Object { '"' + $_.IP + '":1' }) -join ','
    $pac = "function FindProxyForURL(url, host) { var d = {$nama}; var a = {$ipDaftar}; host = host.toLowerCase(); " +
           "if (d[host] || a[host] || dnsDomainIs(host, '.corp.bi.go.id') || /^10\./.test(host)) return 'SOCKS5 127.0.0.1:$($script:SocksAktif)'; return 'DIRECT'; }"
    $pacUrl = 'data:application/x-ns-proxy-autoconfig;base64,' + [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes($pac))
    $arg = @("--proxy-pac-url=`"$pacUrl`"", "--user-data-dir=`"$env:LOCALAPPDATA\ZeenIQ-DualKoneksi-Browser`"", '--no-first-run')
    if ($url) { $arg += $url }
    Start-Process -FilePath $b -ArgumentList $arg
    Status "Browser Dev/DB dibuka$(if ($url) { ": $url" }). Nama server Dev/DB lewat Wi-Fi $Ssid, situs lain lewat internet biasa. Biarkan jendela ini terbuka selama dipakai. (Bila browser itu sudah terbuka sebelum server diubah, tutup lalu buka lagi.)" 'DarkGreen'
}

# ---------- atur server (ubah IP / port, tambah, hapus) ----------
function DialogServer($r, [string]$judul) {
    $d = New-Object Windows.Forms.Form
    $d.Text = $judul; $d.ClientSize = New-Object Drawing.Size(470, 268); $d.FormBorderStyle = 'FixedDialog'
    $d.StartPosition = 'CenterParent'; $d.MaximizeBox = $false; $d.MinimizeBox = $false; $d.Font = $f.Font
    $isian = @{}
    $baris = @(
        @('Hosts', 'Nama server (bisa lebih dari satu, pisah spasi)', $(if ($r) { $r.Hosts } else { '' })),
        @('IP', 'IP server', $(if ($r) { $r.IP } else { '' })),
        @('Port', 'Port server', $(if ($r) { "$($r.Port)" } else { '' })),
        @('Lokal', 'Port lokal 127.0.0.1 (kosong = otomatis)', $(if ($r -and $r.Lokal -gt 0) { "$($r.Lokal)" } else { '' }))
    )
    $yy = 14
    foreach ($b in $baris) {
        $lb = New-Object Windows.Forms.Label; $lb.Text = $b[1]; $lb.SetBounds(14, $yy + 3, 200, 20); $d.Controls.Add($lb)
        $tb = New-Object Windows.Forms.TextBox; $tb.Text = $b[2]; $tb.SetBounds(220, $yy, 236, 24); $d.Controls.Add($tb)
        $isian[$b[0]] = $tb; $yy += 34
    }
    $lb = New-Object Windows.Forms.Label; $lb.Text = 'Jenis'; $lb.SetBounds(14, $yy + 3, 200, 20); $d.Controls.Add($lb)
    $cb = New-Object Windows.Forms.ComboBox; $cb.DropDownStyle = 'DropDownList'; $cb.SetBounds(220, $yy, 236, 24)
    [void]$cb.Items.AddRange(@('db - database (relay 127.0.0.1)', 'web - situs (browser Dev/DB)', 'lain - RDP / SSH / lainnya (relay)'))
    $cb.SelectedIndex = switch ($(if ($r) { $r.Jenis } else { 'db' })) { 'web' { 1 } 'lain' { 2 } default { 0 } }
    $d.Controls.Add($cb); $yy += 36
    $salah = New-Object Windows.Forms.Label; $salah.ForeColor = [Drawing.Color]::Firebrick; $salah.SetBounds(14, $yy, 442, 20); $d.Controls.Add($salah)
    $ok = New-Object Windows.Forms.Button; $ok.Text = 'Simpan'; $ok.SetBounds(282, 228, 85, 28)
    $batal = New-Object Windows.Forms.Button; $batal.Text = 'Batal'; $batal.SetBounds(373, 228, 85, 28); $batal.DialogResult = 'Cancel'
    $d.Controls.AddRange(@($ok, $batal)); $d.AcceptButton = $ok; $d.CancelButton = $batal
    $script:HasilDialog = $null
    $ok.Add_Click({
        $hosts = (@($isian['Hosts'].Text -split '[\s,;]+' | Where-Object { $_ }) -join ' ')
        $ipT = $isian['IP'].Text.Trim(); $alamat = $null
        $port = 0; $lokal = 0
        if (-not $hosts) { $salah.Text = 'Nama server wajib diisi.'; return }
        if (-not [Net.IPAddress]::TryParse($ipT, [ref]$alamat) -or $alamat.AddressFamily -ne 'InterNetwork') { $salah.Text = 'IP server harus alamat IPv4, mis. 10.239.13.100.'; return }
        if (-not [int]::TryParse($isian['Port'].Text.Trim(), [ref]$port) -or $port -lt 1 -or $port -gt 65535) { $salah.Text = 'Port server harus angka 1-65535.'; return }
        $tl = $isian['Lokal'].Text.Trim()
        if ($tl -and (-not [int]::TryParse($tl, [ref]$lokal) -or $lokal -lt 1 -or $lokal -gt 65535)) { $salah.Text = 'Port lokal harus angka 1-65535 (atau kosong).'; return }
        $script:HasilDialog = @{ Hosts = $hosts; IP = $ipT; Port = $port; Lokal = $lokal; Jenis = @('db', 'web', 'lain')[$cb.SelectedIndex] }
        $d.DialogResult = 'OK'; $d.Close()
    })
    [void]$d.ShowDialog($f)
    $script:HasilDialog
}
function TerapkanPerubahan([string]$pesan) {
    SimpanDaftar
    $script:Daftar = @(MuatDaftar)
    [void](MulaiRelay)
    Catat $pesan
    Cek
    Status ($pesan + ' ' + $st.Text) $(if ($st.ForeColor.Name -eq 'DarkGreen') { 'DarkGreen' } else { 'DarkOrange' })
}
function UbahTerpilih {
    $it = $lv.SelectedItems | Select-Object -First 1
    if (-not $it) { Status 'Pilih dulu satu baris di tabel, lalu Ubah.' 'Firebrick'; return }
    $r = $script:Daftar[$it.Tag]
    $h = DialogServer $r "Ubah server - $($r.Label)"
    if (-not $h) { return }
    $r.Hosts = $h.Hosts; $r.Nama = @($h.Hosts -split ' ')[0]; $r.IP = $h.IP; $r.Port = $h.Port; $r.Lokal = $h.Lokal; $r.Jenis = $h.Jenis
    if ($r.Asal -ne 'tambahan') { $r.Asal = 'diubah' }
    TerapkanPerubahan "Server $($r.Label) diubah: $($r.Nama) -> $($r.IP):$($r.Port)$(if ($r.Lokal -gt 0) { ", port lokal $($r.Lokal)" })."
}
function TambahServer {
    $h = DialogServer $null 'Tambah server'
    if (-not $h) { return }
    $label = @($h.Hosts -split ' ')[0]
    if (@($script:Daftar | Where-Object Label -eq $label).Count) { $label = "$label-$($h.Port)" }
    $script:Daftar += [pscustomobject]@{ Label = $label; Nama = @($h.Hosts -split ' ')[0]; IP = $h.IP; Port = $h.Port; Jenis = $h.Jenis; Hosts = $h.Hosts; Lokal = $h.Lokal; Asal = 'tambahan' }
    TerapkanPerubahan "Server ditambahkan: $label -> $($h.IP):$($h.Port)."
}
function HapusTerpilih {
    $it = $lv.SelectedItems | Select-Object -First 1
    if (-not $it) { Status 'Pilih dulu satu baris di tabel, lalu Hapus.' 'Firebrick'; return }
    $r = $script:Daftar[$it.Tag]
    $script:Daftar = @($script:Daftar | Where-Object { $_ -ne $r })
    TerapkanPerubahan "Server $($r.Label) dihapus dari daftar (bisa dikembalikan lewat 'Kembalikan semua ke bawaan')."
}
function KembalikanBawaan {
    Remove-Item -LiteralPath $AturFile -ErrorAction SilentlyContinue
    $script:Daftar = @(MuatDaftar)
    [void](MulaiRelay)
    Catat 'Semua server dikembalikan ke daftar bawaan.'
    Cek
}
$menu = New-Object Windows.Forms.ContextMenuStrip
[void]$menu.Items.Add('Ubah IP / port server terpilih...', $null, { UbahTerpilih })
[void]$menu.Items.Add('Tambah server...', $null, { TambahServer })
[void]$menu.Items.Add('Hapus server terpilih', $null, { HapusTerpilih })
[void]$menu.Items.Add('-')
[void]$menu.Items.Add('Kembalikan semua ke bawaan', $null, { KembalikanBawaan })
$lv.ContextMenuStrip = $menu
$btnAtur.Add_Click({ $menu.Show($btnAtur, 0, $btnAtur.Height) })

# ---------- pembaruan (hanya saat tersambung ke hotspot pemilik alat) ----------
function SidikSendiri {
    if (-not $Self) { return '' }
    $t = [IO.File]::ReadAllText($Self).Replace("`r", '')
    -join ([Security.Cryptography.SHA256]::Create().ComputeHash([Text.Encoding]::ASCII.GetBytes($t)) | ForEach-Object { $_.ToString('x2') })
}
function SidikTerbaru {
    if (-not (Test-Path -LiteralPath $Curl) -or -not (Tcp '192.168.137.1' 18765 1500)) { return '' }
    $ErrorActionPreference = 'Continue'
    $v = "$(& $Curl -s -f -m 4 "$($Halaman)versi/$NamaFile" 2>$null)".Trim()
    if ($v -match '^[0-9a-f]{64}$') { $v } else { '' }
}

$btnCek.Add_Click({ Cek })
$btnUlang.Add_Click({ $script:Wifi = $null; Cek })
$btnWeb.Add_Click({
    $it = $lv.SelectedItems | Select-Object -First 1
    BukaWeb $(if ($it -and $script:Daftar[$it.Tag].Jenis -eq 'web') { Url $script:Daftar[$it.Tag] } else { '' })
})
$lv.Add_DoubleClick({
    $it = $lv.SelectedItems | Select-Object -First 1
    if (-not $it) { return }
    if ($script:Daftar[$it.Tag].Jenis -eq 'web') { BukaWeb (Url $script:Daftar[$it.Tag]) } else { $btnSalin.PerformClick() }
})
$btnSalin.Add_Click({
    $it = $lv.SelectedItems | Select-Object -First 1
    if (-not $it) { Status 'Pilih dulu satu baris di tabel.' 'Firebrick'; return }
    $r = $script:Daftar[$it.Tag]
    if ($r.Jenis -eq 'web') { [Windows.Forms.Clipboard]::SetText((Url $r)); Status "Disalin: $(Url $r) - buka di 'Buka browser Dev/DB', bukan browser biasa." 'DarkGreen'; return }
    if (-not $script:Port.ContainsKey($it.Tag)) {
        Status "Relay untuk server ini belum aktif. Pakai proxy SOCKS 127.0.0.1:$($script:SocksAktif) dengan nama asli $($r.Nama):$($r.Port), atau klik 'Mulai ulang relay'." 'DarkOrange'; return
    }
    $teks = "127.0.0.1:$($script:Port[$it.Tag])"
    [Windows.Forms.Clipboard]::SetText($teks)
    Status "Disalin: $teks - pakai sebagai pengganti $($r.Nama):$($r.Port) di connection string / SQL Developer / Remote Desktop. Jendela ini harus tetap terbuka." 'DarkGreen'
})
$btnVersi.Add_Click({
    Sibuk $true
    try {
        Status 'Memeriksa versi di laptop hotspot ...'
        $v = SidikTerbaru
        if (-not $v) { Status 'Pembaruan hanya bisa saat laptop ini tersambung ke hotspot pemilik alat (ZeenIQ Dev Tools). Atau minta file terbarunya.' 'DarkOrange'; return }
        if ($v -eq (SidikSendiri)) { Status 'Sudah versi terbaru.' 'DarkGreen'; $btnVersi.Text = 'Perbarui'; $btnVersi.ForeColor = [Drawing.Color]::Black; return }
        Status 'Mengambil versi terbaru, jendela ini dibuka ulang sebentar lagi ...' 'DarkGreen'
        $script:Perbarui = $true
        $f.Close()
    } finally { if (-not $f.IsDisposed) { Sibuk $false } }
})

# log relay + pantau Wi-Fi (tersambung ulang -> relay dibuka ulang dengan IP baru)
$timer = New-Object Windows.Forms.Timer; $timer.Interval = 1000
$script:Detik = 0
$timer.Add_Tick({
    $baris = $null; $ada = $false
    while ([ZeenDual]::Log.TryDequeue([ref]$baris)) { $log.AppendText($baris + "`r`n"); $ada = $true }
    if ($ada -and $log.Lines.Count -gt 500) { $log.Lines = $log.Lines[-300..-1] }
    $script:Detik++
    if ($script:Detik % 10 -eq 0) {
        $lama = if ($script:Wifi) { $script:Wifi.IP } else { '' }
        [void](MulaiRelayJikaPerlu)
        $baru = if ($script:Wifi) { $script:Wifi.IP } else { '' }
        if ($lama -ne $baru) { Keadaan; IsiTabel $null $null $null; Catat "Wi-Fi berubah ($(if ($lama) { $lama } else { '-' }) -> $(if ($baru) { $baru } else { 'putus' })), relay dibuka ulang." }
    }
})

[void](MulaiRelay)
Keadaan; IsiTabel $null $null $null
Status 'Memeriksa koneksi ...'
$f.Add_Shown({
    $timer.Start()
    if (Test-Path -LiteralPath $AturFile) { Catat "Memakai daftar server yang sudah diubah ($AturFile)." }
    Cek
    $v = SidikTerbaru
    if ($v -and $v -ne (SidikSendiri)) { $btnVersi.Text = 'Perbarui - ADA VERSI BARU'; $btnVersi.ForeColor = [Drawing.Color]::DarkGreen; $btnVersi.Font = New-Object Drawing.Font('Segoe UI', 9, [Drawing.FontStyle]::Bold) }
})
$f.Add_FormClosed({ $timer.Stop(); [ZeenDual]::StopAll() })
[void]$f.ShowDialog()
if ($Perbarui) { exit 10 }
