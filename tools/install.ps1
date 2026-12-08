# Links the addon folder into the WoW Forever AddOns folder (folder junction, no admin needed).
param(
  [string]$AddOns = 'E:\Blizzard Games\World of Warcraft\_forever_\Interface\AddOns'
)
$src = Join-Path (Split-Path $PSScriptRoot -Parent) 'BBsWishList'
$dst = Join-Path $AddOns 'BBsWishList'
if (-not (Test-Path $src)) { Write-Error "Addon folder not found: $src"; exit 1 }
if (-not (Test-Path $AddOns)) { Write-Error "AddOns folder not found: $AddOns"; exit 1 }
if (Test-Path $dst) {
  $item = Get-Item $dst -Force
  if ($item.LinkType -eq 'Junction') { Write-Host "Already linked: $dst -> $($item.Target)"; exit 0 }
  Write-Error "$dst already exists and is not a junction. Move it away first."; exit 1
}
New-Item -ItemType Junction -Path $dst -Target $src | Out-Null
Write-Host "Linked $dst -> $src"
