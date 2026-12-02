# Pasang plugin, skill, aturan CLAUDE.md, dan alat pendukung Claude Code yang
# direkomendasikan ke akun Claude yang AKTIF (CLAUDE_CONFIG_DIR; kosong = ~\.claude).
# Aman dijalankan ulang: yang sudah terpasang dilewati/diperbarui.
# Dijalankan dari tombol "Pasang Plugin & Alat Claude" di tab Prasyarat.

$ErrorActionPreference = 'Continue'
$env:CLAUDE_CODE_PLUGIN_GIT_TIMEOUT_MS = '900000'   # clone marketplace besar bisa > 2 menit
$configDir = if ($env:CLAUDE_CONFIG_DIR) { $env:CLAUDE_CONFIG_DIR } else { Join-Path $env:USERPROFILE '.claude' }
$gagal = New-Object System.Collections.Generic.List[string]

function Judul($t) { Write-Host ''; Write-Host "== $t" -ForegroundColor Cyan }
function Jalan($label, [scriptblock]$cmd) {
    Write-Host "-> $label"
    & $cmd 2>&1 | Select-Object -Last 2 | ForEach-Object { Write-Host "   $_" }
    if ($LASTEXITCODE -ne 0) { $gagal.Add($label) }
}

Write-Host "Akun Claude tujuan: $configDir" -ForegroundColor Yellow

foreach ($exe in 'claude', 'npm') {
    if (-not (Get-Command $exe -ErrorAction SilentlyContinue)) {
        Write-Host "'$exe' tidak ditemukan. Pasang Claude Code dan Node.js dulu, lalu ulangi." -ForegroundColor Red
        exit 1
    }
}

Judul 'Marketplace plugin'
$marketplaces = @(
    'anthropics/claude-plugins-official',
    'https://github.com/anthropics/skills.git',
    'https://github.com/heydamir/unslop.git',
    'https://github.com/openai/codex-plugin-cc.git',
    'https://github.com/JuliusBrussee/caveman.git',
    'https://github.com/lemomo-ai/lemo-opuscar.git'
)
foreach ($m in $marketplaces) { Jalan "marketplace $m" { claude plugin marketplace add $m } }

Judul 'Plugin'
$plugins = @(
    'superpowers@claude-plugins-official',
    'document-skills@anthropic-agent-skills',
    'example-skills@anthropic-agent-skills',
    'unslop@heydamir',
    'codex@openai-codex',
    'caveman@caveman',
    'lemo-opuscar@lemolab'
)
foreach ($p in $plugins) { Jalan "plugin $p" { claude plugin install $p } }

Judul 'Skill (open-code-review, impeccable)'
# skills CLI memasang ke folder skills milik CLAUDE_CONFIG_DIR.
Jalan 'skill open-code-review' { npx -y skills add alibaba/open-code-review -g -a claude-code -s '*' -y --copy }
Jalan 'skill impeccable' { npx -y skills add pbakaus/impeccable -g -a claude-code -s impeccable -y --copy }

Judul 'Skill bawaan ZeenIQ (horror-game, ...)'
# Skill buatan sendiri yang ikut dalam aplikasi: scripts\claude\skills\<nama>\SKILL.md
$skillsDst = Join-Path $configDir 'skills'
New-Item -ItemType Directory -Force -Path $skillsDst | Out-Null
Get-ChildItem (Join-Path $PSScriptRoot 'skills') -Directory -ErrorAction SilentlyContinue | ForEach-Object {
    Copy-Item $_.FullName -Destination $skillsDst -Recurse -Force
    Write-Host "-> skill $($_.Name)"
}

Judul 'Aturan CLAUDE.md (Karpathy + review otomatis)'
$template = Join-Path $PSScriptRoot 'CLAUDE.template.md'
$target = Join-Path $configDir 'CLAUDE.md'
New-Item -ItemType Directory -Force -Path $configDir | Out-Null
$isi = if (Test-Path $target) { Get-Content $target -Raw } else { '' }
if ($isi -match 'Think Before Coding' -and $isi -match 'open-code-review-delegate') {
    Write-Host '-> sudah ada, dilewati'
} else {
    # Tambahkan di akhir - aturan milik pengguna yang sudah ada tidak ditimpa.
    $tambahan = Get-Content $template -Raw
    if ($isi) { $tambahan = "`r`n`r`n" + $tambahan }
    Add-Content -Path $target -Value $tambahan -Encoding UTF8
    Write-Host "-> ditambahkan ke $target"
}

Judul 'Alat pendukung (npm global)'
Jalan 'agent-browser, Codex CLI, ocr' { npm install -g agent-browser @openai/codex @alibaba-group/open-code-review }
Jalan 'browser untuk agent-browser' { agent-browser install }

Judul 'ffmpeg (untuk lemo-opuscar)'
# PATH shell ini bisa belum memuat ffmpeg yang baru dipasang winget -> cek daftar winget juga.
$adaFfmpeg = (Get-Command ffmpeg -ErrorAction SilentlyContinue) -or
    ((Get-Command winget -ErrorAction SilentlyContinue) -and (winget list --id Gyan.FFmpeg -e 2>$null | Select-String 'Gyan.FFmpeg'))
if ($adaFfmpeg) {
    Write-Host '-> sudah ada, dilewati'
} elseif (Get-Command winget -ErrorAction SilentlyContinue) {
    Jalan 'ffmpeg' { winget install --id Gyan.FFmpeg -e --accept-source-agreements --accept-package-agreements }
} else {
    Write-Host '-> winget tidak ada; pasang ffmpeg 7+ manual' -ForegroundColor Yellow
}

Write-Host ''
if ($gagal.Count -eq 0) {
    Write-Host 'Selesai, semua terpasang.' -ForegroundColor Green
} else {
    Write-Host "Selesai, tapi $($gagal.Count) langkah gagal (bisa dijalankan ulang):" -ForegroundColor Yellow
    $gagal | ForEach-Object { Write-Host "   - $_" -ForegroundColor Yellow }
}
Write-Host 'Untuk Codex: jalankan /codex:setup sekali untuk login.'
