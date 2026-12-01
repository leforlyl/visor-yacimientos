$ErrorActionPreference = "Stop"
$src = "C:\Users\alefo\Downloads\Yacimientos.xlsx"
$out = "C:\Users\alefo\AppData\Local\Temp\claude\C--Users-alefo-OneDrive-Documents-Proyecto-Visor\0cbf3b5e-9124-4538-bc9d-701da810fefe\scratchpad\xlsx"
if (-not (Test-Path $out)) { New-Item -ItemType Directory -Path $out | Out-Null }

$xl = New-Object -ComObject Excel.Application
$xl.Visible = $false
$xl.DisplayAlerts = $false
$wb = $xl.Workbooks.Open($src, 0, $true)

"=== HOJAS ==="
$i = 0
foreach ($ws in $wb.Worksheets) {
    $i++
    $ur = $ws.UsedRange
    $rows = $ur.Rows.Count
    $cols = $ur.Columns.Count
    $vis = switch ($ws.Visible) { -1 { "visible" } 0 { "oculta" } 2 { "muy oculta" } default { $ws.Visible } }
    "{0,2}. {1,-40} filas={2,7} cols={3,4}  {4}" -f $i, $ws.Name, $rows, $cols, $vis
}

""
"=== TABLAS / OBJETOS ==="
foreach ($ws in $wb.Worksheets) {
    foreach ($lo in $ws.ListObjects) { "  [$($ws.Name)] ListObject: $($lo.Name)  rango=$($lo.Range.Address(0,0))" }
    if ($ws.PivotTables().Count -gt 0) { "  [$($ws.Name)] PivotTables: $($ws.PivotTables().Count)" }
}

""
"=== EXPORTANDO A CSV ==="
$idx = 0
foreach ($ws in $wb.Worksheets) {
    $idx++
    if ($ws.Visible -ne -1) { "  saltada (oculta): $($ws.Name)"; continue }
    $safe = ($ws.Name -replace '[\\/:*?"<>|]', '_')
    $path = Join-Path $out ("{0:d2}_{1}.csv" -f $idx, $safe)
    $ws.Copy()
    $nwb = $xl.ActiveWorkbook
    $nwb.SaveAs($path, 62)   # xlCSVUTF8
    $nwb.Close($false)
    "  -> $path"
}

$wb.Close($false)
$xl.Quit()
[void][System.Runtime.InteropServices.Marshal]::ReleaseComObject($xl)
[GC]::Collect()
