# ============================================================
#  БЭКАП ВАЖНЫХ ДАННЫХ С ДИСКА C: ПЕРЕД ПЕРЕУСТАНОВКОЙ
#  Копирует Документы, Изображения, Музыку, (по выбору) Видео и
#  Загрузки, файлы со стола. Запускать ДО форматирования C:.
# ============================================================

$ErrorActionPreference = 'Continue'

# --- куда копировать (флешка/внешний диск) ---
Write-Host "Подключи внешний диск/флешку." -ForegroundColor Cyan
$dst = Read-Host "Введи путь назначения (например E:\Backup)"
if ([string]::IsNullOrWhiteSpace($dst)) { Write-Host "Путь не задан. Выход."; exit }
# Полный путь ДО создания папки: проверки ниже должны отказать раньше, чем что-то появится на диске.
try {
  $raw = $dst.Trim().Trim('"')
  # \\?\C:\... и \\.\... обходят проверки ниже, HKLM:\... — не папка на диске
  if ($raw.StartsWith('\\?\') -or $raw.StartsWith('\\.\') -or $raw -match '^[A-Za-z]{2,}:') { throw 'unsupported path form' }
  $dstFull = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($raw)
  $dstFull = [IO.Path]::GetFullPath($dstFull).TrimEnd('\')
  # «//?/C:/...» превращается в «\\?\C:\...» только здесь; имя устройства (CON, NUL, COM1…) Windows не даст удалить
  if ($dstFull.StartsWith('\\?\') -or $dstFull.StartsWith('\\.\')) { throw 'unsupported path form' }
  $leaf = (Split-Path $dstFull -Leaf).Split('.')[0].Trim().ToUpperInvariant()
  if ($leaf -match '^(CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])$') { throw 'device name' }
  if ($dstFull -match '^[A-Za-z]:$') { $dstFull += '\' }   # корень диска остаётся «E:\», а не «E:» (текущая папка диска)
} catch { $dstFull = $null }
if (-not $dstFull -or -not (Test-Path -LiteralPath ([IO.Path]::GetPathRoot($dstFull + '\')))) {
  Write-Host "Не могу найти диск или папку для пути: $dst" -ForegroundColor Red
  pause; exit 1
}
# Бэкап делают перед переустановкой: системный диск будут форматировать, копия на нём пропадёт вместе с ним.
$sysDrive = $env:SystemDrive.TrimEnd('\')
if ([IO.Path]::GetPathRoot($dstFull).TrimEnd('\') -ieq $sysDrive) {
  Write-Host "Путь на системном диске $sysDrive — его будут форматировать. Выбери флешку или внешний диск." -ForegroundColor Red
  pause; exit 1
}

# Настоящие папки пользователя: с OneDrive «Документы» и «Рабочий стол» живут не в %USERPROFILE%,
# поэтому путь берём у Windows, а не склеиваем сами.
function Known($special, $fallback) {
  $p = [Environment]::GetFolderPath($special)
  if ([string]::IsNullOrWhiteSpace($p)) { $p = Join-Path $env:USERPROFILE $fallback }
  return $p
}
$folders = [ordered]@{
  'Documents' = Known 'MyDocuments' 'Documents'
  'Pictures'  = Known 'MyPictures'  'Pictures'
  'Music'     = Known 'MyMusic'     'Music'
  'Videos'    = Known 'MyVideos'    'Videos'
  'Downloads' = Join-Path $env:USERPROFILE 'Downloads'
}
$desktop = Known 'Desktop' 'Desktop'

# Назначение внутри копируемой папки (например Документы\Backup) — robocopy копировал бы копию в саму себя;
# «D:\» при Документах в D:\Documents — копировал бы папку в неё же. Ссылки (junction), короткие имена 8.3 и
# сетевой путь к этому же диску (\\ПК\C$\...) не распознаются: выбирай внешний диск.
$sources = [ordered]@{}
foreach ($k in $folders.Keys) { $sources[$k] = $folders[$k] }
$sources['Desktop'] = $desktop
foreach ($name in $sources.Keys) {
  $pFull = [IO.Path]::GetFullPath($sources[$name]).TrimEnd('\')
  $inside = ($dstFull + '\').StartsWith($pFull + '\', [StringComparison]::OrdinalIgnoreCase)
  $same = [string]::Equals((Join-Path $dstFull $name), $pFull, [StringComparison]::OrdinalIgnoreCase)
  if ($inside -or $same) {
    Write-Host "Папка назначения пересекается с копируемой папкой ($pFull). Выбери другой диск или папку." -ForegroundColor Red
    pause; exit 1
  }
}
try { New-Item -ItemType Directory -Force -Path $dstFull -ErrorAction Stop | Out-Null }
catch { Write-Host "Не могу создать папку ${dstFull}: $($_.Exception.Message)" -ForegroundColor Red; pause; exit 1 }
if (-not (Test-Path -LiteralPath $dstFull -PathType Container)) {   # New-Item -Force молчит, если там файл
  Write-Host "Не могу создать папку ${dstFull}: на этом месте файл или нет доступа." -ForegroundColor Red; pause; exit 1
}
$dst = $dstFull
$drive = (Get-Item -LiteralPath $dstFull).PSDrive
if ($folders.Values + $desktop | Where-Object { $_ -like '*OneDrive*' }) {
  Write-Host "Часть папок в OneDrive: файлы «только в облаке» при копировании скачаются (нужны интернет и место на C:)." -ForegroundColor Yellow
}

# что копируем целиком / что — по вопросу (крупное, с мусором)
$copyFull = @('Documents','Pictures','Music')
$copyBig  = @('Videos','Downloads')

$problems = New-Object System.Collections.Generic.List[string]

# robocopy: код выхода 0-7 — успех (скопировано, пропущено одинаковое, лишние файлы), 8 и больше — ошибки.
function Invoke-Copy($from, $to, $label) {
  robocopy $from $to /E /XJ /R:1 /W:1 /NFL /NDL /NJH /NJS | Out-Null
  if ($LASTEXITCODE -ge 8) { $problems.Add("$label (robocopy, код $LASTEXITCODE)") }
}

function Copy-Folder($name) {
  $from = $folders[$name]
  if (-not (Test-Path -LiteralPath $from)) { Write-Host "  нет папки: $from" -ForegroundColor DarkGray; return }
  $to = Join-Path $dst $name
  $size = [math]::Round((Get-ChildItem -LiteralPath $from -Recurse -File -EA SilentlyContinue | Measure-Object Length -Sum).Sum/1GB,2)
  Write-Host ("Копирую {0} ({1} ГБ) из {2}..." -f $name,$size,$from) -ForegroundColor Cyan
  Invoke-Copy $from $to $name
}

Write-Host "`n--- ОБЫЧНЫЕ ПАПКИ ---" -ForegroundColor Green
foreach ($f in $copyFull) { Copy-Folder $f }

Write-Host "`n--- КРУПНЫЕ ПАПКИ (проверь, что хватает места) ---" -ForegroundColor Yellow
if ($drive -and $drive.Free) {
  $free = [math]::Round($drive.Free/1GB,1)
  Write-Host "Свободно на $($drive.Name): $free ГБ" -ForegroundColor Yellow
}
foreach ($f in $copyBig) {
  $ans = Read-Host "Копировать '$f'? (д/н)"
  if ($ans -match '^[дДdDyY]') { Copy-Folder $f }
}

Write-Host "`n--- РАБОЧИЙ СТОЛ ---" -ForegroundColor Green
$deskTo = Join-Path $dst 'Desktop'
try { New-Item -ItemType Directory -Force -Path $deskTo -ErrorAction Stop | Out-Null }
catch { $problems.Add("Desktop: $($_.Exception.Message)") }
# что пропустить на рабочем столе (части имён; допиши своё)
$skip = @()
if (Test-Path -LiteralPath $desktop) {
  Get-ChildItem -LiteralPath $desktop | Where-Object {
    $n = $_.Name
    -not ($skip | Where-Object { $n -like "*$_*" })
  } | ForEach-Object {
    Write-Host "  + $($_.Name)" -ForegroundColor DarkGray
    if ($_.PSIsContainer) { Invoke-Copy $_.FullName (Join-Path $deskTo $_.Name) "Desktop\$($_.Name)" }
    else {
      $item = $_
      try { Copy-Item -LiteralPath $item.FullName -Destination $deskTo -Force -ErrorAction Stop }
      catch { $problems.Add("Desktop\$($item.Name): $($_.Exception.Message)") }
    }
  }
}

if ($problems.Count -eq 0) {
  Write-Host "`n=== БЭКАП ГОТОВ: $dst ===" -ForegroundColor Green
} else {
  Write-Host "`n=== БЭКАП С ОШИБКАМИ: $dst ===" -ForegroundColor Red
  Write-Host "Не скопировалось целиком (проверь, прежде чем форматировать C:):" -ForegroundColor Red
  $problems | ForEach-Object { Write-Host "  - $_" -ForegroundColor Red }
}
pause
