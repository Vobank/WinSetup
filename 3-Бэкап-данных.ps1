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
New-Item -ItemType Directory -Force -Path $dst | Out-Null
$root = (Get-Item $dst).PSDrive.Name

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

# Папка назначения внутри копируемой (например Документы\Backup) — robocopy копировал бы копию в саму себя.
$dstFull = (Resolve-Path $dst).Path.TrimEnd('\') + '\'
foreach ($p in @($folders.Values) + $desktop) {
  $pFull = $p.TrimEnd('\') + '\'
  if ($dstFull.StartsWith($pFull, [StringComparison]::OrdinalIgnoreCase)) {
    Write-Host "Папка назначения лежит внутри копируемой папки ($p). Выбери другой диск или папку." -ForegroundColor Red
    pause; exit 1
  }
}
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
  if (-not (Test-Path $from)) { Write-Host "  нет папки: $from" -ForegroundColor DarkGray; return }
  $to = Join-Path $dst $name
  $size = [math]::Round((Get-ChildItem $from -Recurse -File -EA SilentlyContinue | Measure-Object Length -Sum).Sum/1GB,2)
  Write-Host ("Копирую {0} ({1} ГБ) из {2}..." -f $name,$size,$from) -ForegroundColor Cyan
  Invoke-Copy $from $to $name
}

Write-Host "`n--- ОБЫЧНЫЕ ПАПКИ ---" -ForegroundColor Green
foreach ($f in $copyFull) { Copy-Folder $f }

Write-Host "`n--- КРУПНЫЕ ПАПКИ (проверь, что хватает места) ---" -ForegroundColor Yellow
$free = [math]::Round((Get-PSDrive $root).Free/1GB,1)
Write-Host "Свободно на $($root): $free ГБ" -ForegroundColor Yellow
foreach ($f in $copyBig) {
  $ans = Read-Host "Копировать '$f'? (д/н)"
  if ($ans -match '^[дДdDyY]') { Copy-Folder $f }
}

Write-Host "`n--- РАБОЧИЙ СТОЛ ---" -ForegroundColor Green
$deskTo = Join-Path $dst 'Desktop'
New-Item -ItemType Directory -Force -Path $deskTo | Out-Null
# что пропустить на рабочем столе (части имён; допиши своё)
$skip = @()
if (Test-Path $desktop) {
  Get-ChildItem $desktop | Where-Object {
    $n = $_.Name
    -not ($skip | Where-Object { $n -like "*$_*" })
  } | ForEach-Object {
    Write-Host "  + $($_.Name)" -ForegroundColor DarkGray
    if ($_.PSIsContainer) { Invoke-Copy $_.FullName (Join-Path $deskTo $_.Name) "Desktop\$($_.Name)" }
    else {
      $item = $_
      try { Copy-Item $item.FullName $deskTo -Force -ErrorAction Stop }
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
