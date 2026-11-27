# frame_writer 書き込みパス解析
$csv = "c:\Git\TangMega138KPro\sdcard2dvi\impl\wave\sdcard2dvi_core0.csv"

# 列インデックス
$I_px_valid = 45
$I_rd_active = 46
$I_vin_vs_n = 47
$I_vin_de = 48
$I_frame_done = 49
$I_wr_halt = 50
$I_out_px = 51      # バス値 (16進2桁 x2 = 16bit表示)
$I_out_hi = 52      # out_px[15:8] 用の上位8bit分解は列52-59
$I_pass = 68
$I_pipe_rst = 71
$I_sd_done = 72

$c = Get-Content $csv
# ヘッダー部の行数を特定
$dataStart = 0
for($i=0; $i -lt $c.Count; $i++){
    if($c[$i] -match "^time unit"){ $dataStart = $i + 1; break }
}
Write-Output ("データ開始行: $dataStart / 総行数: " + $c.Count)

$frameDoneCount = 0
$sdDoneSeen = 0
$passSeq = @()
$maxOutPx = 0
$vinDeHi = 0
$prev = ""
$prevRdy = ""
$doneRows = New-Object System.Collections.Generic.List[int]

$n = 0
foreach($line in ($c | Select-Object -Skip $dataStart)){
    $f = $line -split ","
    if($f.Count -lt 73){ continue }
    $n++

    $fd = $f[$I_frame_done].Trim()
    $rd = $f[$I_rd_active].Trim()
    $de = $f[$I_vin_de].Trim()
    $sd = $f[$I_sd_done].Trim()
    $ps = $f[$I_pass].Trim()
    $op = $f[$I_out_px].Trim()

    if($fd -eq "1"){ $frameDoneCount++ ; $doneRows.Add($n) }
    if($sd -eq "1"){ $sdDoneSeen++ }
    if($de -eq "1"){ $vinDeHi++ }
    if($ps -ne $prev){ if($ps -match "^[0-9A-F]+$"){ $passSeq += $ps }; $prev = $ps }
}
Write-Output ("解析行数: $n")
Write-Output ("frame_done=1 行数: $frameDoneCount  (位置: " + (($doneRows | Select-Object -First 10) -join ", ") + ")")
Write-Output ("sd_done=1 行数: $sdDoneSeen")
Write-Output ("vin_de=1 行数: $vinDeHi")
Write-Output ("pass_cnt 遷移系列: " + (($passSeq | Select-Object -First 12) -join " -> "))