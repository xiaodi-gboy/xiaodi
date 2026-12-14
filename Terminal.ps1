$ErrorActionPreference = 'Stop'
$seats = @('自己','下家','上家')
function Format-Ranks([string]$text) {
    if (!$text) { return '过' }
    return ($text.ToCharArray() -join ' ').Replace('T','10')
}
function Read-Ranks([string]$prompt) {
    return (Read-Host $prompt).Trim().ToUpperInvariant().Replace('10','T')
}
Write-Host '跑得快军师  |  三人 16 张  |  必须管  |  炸弹 10 分' -ForegroundColor Cyan
$initial = (Read-Ranks '初始手牌，直接回车载入示例').Replace(' ','')
if (!$initial) { $initial='334455667789TJQA' }
$first = Read-Host '先手  0 自己  1 下家  2 上家  [0]'
if (!$first) { $first='0' }
$room = Read-Host '房间  0 上轮先跑  1 开门见三  2 三家加倍  3 加倍且开门见三  [0]'
$opening = if ($room -in '1','3') { '1' } else { '0' }
$multiple = if ($room -in '2','3') { '4' } else { '1' }
$limit = 3
$actions = ''
while ($true) {
    $data = & .\Engine.exe "$initial" "$first$opening$multiple" "$actions" | ConvertFrom-Json
    if (!$data) { throw '未收到结果' }
    if ($data.error) { Write-Host $data.error -ForegroundColor Yellow }
    else {
        if ($data.neural) { Write-Host '策略网络已加载' -ForegroundColor DarkCyan }
        Write-Host ('手牌  '+(Format-Ranks $data.hand)) -ForegroundColor White
        Write-Host "下家 $($data.counts[1]) 张    上家 $($data.counts[2]) 张"
        Write-Host '3 4 5 6 7 8 9 T J Q K A 2' -ForegroundColor Cyan
        Write-Host ($data.pool -join ' ')
        if ($data.winner -ge 0) { Write-Host ($seats[$data.winner]+'先走'); break }
        if ($data.samples -ge 8) {
            Write-Host ('持炸估算  下家 {0:P0}    上家 {1:P0}' -f ($data.risks[0][0]/$data.samples),($data.risks[1][0]/$data.samples))
        }
        foreach ($o in ($data.options | Select-Object -First $limit)) {
            $summary = if ($data.samples -ge 8) {
                '预计 {0:N1} 分    模拟先走 {1:P0}' -f $o.net,($o.wins/$data.samples)
            } else { '样本不足' }
            Write-Host ('{0,-26}  {1}    剩 {2} 手' -f (Format-Ranks $o.move),$summary,$o.remaining) -ForegroundColor Green
        }
        Write-Host ('轮到'+$seats[$data.turn]+'出牌') -ForegroundColor Cyan
    }
    $move = Read-Ranks '空格分隔各手，- 过，M 完整或精简，U 撤销，X 退出'
    if ($move -eq 'M') { $limit = if ($limit -eq 3) { 1 } else { 3 }; continue }
    if ($move -eq 'X') { break }
    if ($move -eq 'U') { $actions = ($actions -replace '\s*\S+$','').Trim(); continue }
    $actions = "$actions $move".Trim()
}
