param($Mode="mobile",$Style="all",$Width=624,$View="studio",$Root=$env:WORKSHOP_SHOT_DIR)
$ErrorActionPreference="Stop"
$Columns=4
if (-not $Root) { throw "Set WORKSHOP_SHOT_DIR to the capture directory." }
Add-Type -AssemblyName System.Drawing
$models = 'ГРІМ-7','ГРІМ-7М','СТРІЛА-8','КВАД-5','СОКІЛ VTOL','Тактичний БПЛА','АТЛАНТ-6','АЛЬБАТРОС-100','КРЕЧЕТ R1','ВИХОР JET','ДЖМІЛЬ-3','СОКІЛ-5','БУРЕВІЙ-7','ПРИВИД-0','КОМАР-3','ДЖМІЛЬ-5'
$styles = 'ice','stealth','cyberpunk','racing_red','arctic','forest','desert','toxic','royal_gold','electric_blue','lava','ukraine','factory'
$font=[Drawing.Font]::new('Segoe UI',[Math]::Max(9,$Width/31),[Drawing.FontStyle]::Bold)
function Write-ContactSheet($key) {
 $height=[int]($Width*0.625)
 $margin=[int]($Width*0.08)
 $byModel=$key -match '^\d+$'
 $bitmap=[Drawing.Bitmap]::new(($Width+4)*$Columns,($height+$margin)*4)
 $graphics=[Drawing.Graphics]::FromImage($bitmap)
 $graphics.Clear([Drawing.Color]::FromArgb(21,27,34))
 $graphics.InterpolationMode='HighQualityBicubic'
 for($i=0;$i -lt $(if($byModel){13}else{16});$i++){
  $index=if($byModel){[int]$key}else{$i}
  $pidName=if($byModel){$styles[$i]}else{$key}
  $file="$Root/$Mode/{0:d2}_{1}_{2}.png" -f $index,$pidName,$View
  if($View -ne "studio"){$file=$file.Replace(".png",".jpg")}
  if(!(Test-Path -LiteralPath $file)){ throw "Missing frame $file" }
  $im=[Drawing.Image]::FromFile($file)
  $x=($i%$Columns)*($Width+4)
  $y=[int][Math]::Floor($i/$Columns)*($height+$margin)
  $graphics.DrawImage($im,$x,$y,$Width,$height)
  $graphics.DrawString(('{0:d2}   {1}    /    {2}' -f $index,$models[$index],$pidName.ToUpperInvariant().Replace('_',' ')),$font,[Drawing.Brushes]::White,$x+6,$y+$height+2)
  $im.Dispose()
 }
 $bitmap.Save("$Root/$Mode/$key-$View.jpg",[Drawing.Imaging.ImageFormat]::Jpeg)
 $graphics.Dispose()
 $bitmap.Dispose()
}
if($Style -eq 'all'){foreach($key in ($styles+(0..15))){Write-ContactSheet $key}}else{Write-ContactSheet $Style}
$font.Dispose()
