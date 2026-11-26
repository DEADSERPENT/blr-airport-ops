<#
 Builds the Windows release and packages it for the Microsoft Store.

   .\tools\build_store.ps1 -IdentityName "12345Deadserpent.BLRAirportOps" `
       -Publisher "CN=XXXXXXXX-XXXX-XXXX-XXXX-XXXXXXXXXXXX" -PublisherDisplay "Deadserpent Studios"

 The three identity values are in Partner Center > your app > Product management > Product identity.
 Output goes to store\out\:
   BLR-Airport-Ops-<version>-Setup.exe  installer (choose folder, Installed apps entry, uninstaller)
   BLR-Airport-Ops-<version>-win64.zip   portable build (no install)
   BLR-Airport-Ops-<version>.msix        Store package (upload this; Microsoft signs it on publish)
 Add -TestSign to also sign the .msix with a throw-away local certificate so you can install it on this PC.
#>
param(
  [string]$IdentityName = "DeadserpentStudios.BLRAirportOps",
  [string]$Publisher = "CN=Deadserpent Studios",
  [string]$PublisherDisplay = "Deadserpent Studios",
  [string]$Godot = "$env:USERPROFILE\Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe",
  [string]$Rcedit = "$env:USERPROFILE\tools\rcedit\rcedit-x64.exe",
  [switch]$TestSign
)
$ErrorActionPreference = "Stop"
$root = Split-Path $PSScriptRoot -Parent
Set-Location $root
$kit = Get-ChildItem "${env:ProgramFiles(x86)}\Windows Kits\10\bin\10.*\x64" -Directory -ErrorAction SilentlyContinue | Where-Object { Test-Path "$($_.FullName)\makeappx.exe" } | Sort-Object Name | Select-Object -Last 1
if (-not $kit) { throw "Windows SDK (makeappx.exe) not found. Install the Windows 10/11 SDK." }
if (-not (Test-Path $Godot)) { throw "Godot not found at $Godot" }

$ver = ((Select-String -Path project.godot -Pattern '^config/version="(.+)"').Matches[0].Groups[1].Value) + ".0"
$out = Join-Path $root "store\out"
$stage = Join-Path $out "stage"
if (Test-Path $out) { Remove-Item $out -Recurse -Force }
New-Item -ItemType Directory $stage | Out-Null

# 1. export (release template, PCK embedded in the exe)
# Godot's own icon step drops the GODOT_ICON entry the game window uses, which leaves a generic taskbar icon.
# So the icon and version details are written into a copy of the Windows template first (rcedit keeps GODOT_ICON),
# and the game is exported from that patched template.
if (-not (Test-Path $Rcedit)) { throw "rcedit not found at $Rcedit (needed for the taskbar icon)" }
$tplSrc = Get-ChildItem "$env:APPDATA\Godot\export_templates\*\windows_release_x86_64.exe" | Sort-Object LastWriteTime | Select-Object -Last 1
if (-not $tplSrc) { throw "Godot Windows export template not installed" }
$tplDir = Join-Path $out "template"
New-Item -ItemType Directory $tplDir | Out-Null
$tpl = Join-Path $tplDir "windows_release_x86_64.exe"
Copy-Item $tplSrc.FullName $tpl
$copy = "$([char]0xA9) 2026 Deadserpent Studios. All rights reserved."
& $Rcedit $tpl --set-icon "$root\icon.ico" --set-file-version "$ver" --set-product-version "$ver" `
  --set-version-string CompanyName "Deadserpent Studios" --set-version-string ProductName "BLR Airport Ops" `
  --set-version-string FileDescription "Airport Management Strategy Simulation Game" --set-version-string LegalCopyright $copy `
  --set-version-string OriginalFilename "BLR Airport Ops.exe" --set-version-string InternalName "BLR Airport Ops"
if ($LASTEXITCODE -ne 0) { throw "rcedit failed" }
$presetPath = Join-Path $root "export_presets.cfg"
$presetBackup = [IO.File]::ReadAllText($presetPath, [Text.Encoding]::UTF8)
try {
  $patched = $presetBackup -replace 'custom_template/release=".*"', ('custom_template/release="' + ($tpl.Replace('\', '/')) + '"')
  $patched = $patched -replace 'application/modify_resources=true', 'application/modify_resources=false'
  [IO.File]::WriteAllText($presetPath, $patched, (New-Object Text.UTF8Encoding $false))
  & $Godot --headless --path $root --export-release "Windows Desktop" "$stage\BLR Airport Ops.exe"
} finally {
  [IO.File]::WriteAllText($presetPath, $presetBackup, (New-Object Text.UTF8Encoding $false))
}
if (-not (Test-Path "$stage\BLR Airport Ops.exe")) { throw "Export failed" }
$exeHash = (Get-FileHash "$stage\BLR Airport Ops.exe" -Algorithm SHA256).Hash

# 2. direct-download zip (exe + how-to-play)
$zipDir = Join-Path $out "zip"
New-Item -ItemType Directory $zipDir | Out-Null
Copy-Item "$stage\BLR Airport Ops.exe" $zipDir
Copy-Item "$root\store\HOW_TO_PLAY.txt" $zipDir
$zip = Join-Path $out "BLR-Airport-Ops-v$($ver.TrimEnd('0').TrimEnd('.'))-win64.zip"
Compress-Archive -Path "$zipDir\*" -DestinationPath $zip
Remove-Item $zipDir -Recurse -Force

# 2b. installer (player picks the install folder; adds the game to Installed apps / Control Panel)
$iscc = @("$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe", "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe", "$env:ProgramFiles\Inno Setup 6\ISCC.exe") | Where-Object { Test-Path $_ } | Select-Object -First 1
if ($iscc) {
  & $iscc "/DAppVersion=$($ver.Substring(0, $ver.LastIndexOf('.')))" "/DSourceExe=$stage\BLR Airport Ops.exe" "/DRepoRoot=$root" "/DOutDir=$out" "$root\store\installer.iss"
  if ($LASTEXITCODE -ne 0) { throw "Inno Setup failed" }
} else { Write-Warning "Inno Setup 6 not found - installer skipped." }

# 3. MSIX
Copy-Item "$root\store\Assets" "$stage\Assets" -Recurse
(Get-Content "$root\store\AppxManifest.template.xml" -Raw).
  Replace("@@IDENTITY_NAME@@", $IdentityName).Replace("@@PUBLISHER@@", $Publisher).
  Replace("@@PUBLISHER_DISPLAY@@", $PublisherDisplay).Replace("@@VERSION@@", $ver) |
  Set-Content "$stage\AppxManifest.xml" -Encoding utf8
$msix = Join-Path $out "BLR-Airport-Ops-$ver.msix"
& "$($kit.FullName)\makeappx.exe" pack /d $stage /p $msix /o
if ($LASTEXITCODE -ne 0) { throw "makeappx failed" }

if ($TestSign) {
  $cert = New-SelfSignedCertificate -Type Custom -Subject $Publisher -KeyUsage DigitalSignature -FriendlyName "BLR Airport Ops test" -CertStoreLocation "Cert:\CurrentUser\My" -TextExtension @("2.5.29.37={text}1.3.6.1.5.5.7.3.3", "2.5.29.19={text}")
  & "$($kit.FullName)\signtool.exe" sign /fd SHA256 /sha1 $cert.Thumbprint $msix
  Write-Host "Test-signed. To install locally, trust the cert once (admin): Export-Certificate -Cert Cert:\CurrentUser\My\$($cert.Thumbprint) -FilePath store\out\test.cer ; then import it into Local Machine > Trusted People."
}

Remove-Item $stage -Recurse -Force
Write-Host "`nVersion $ver`nSHA256 of exe: $exeHash`nOutputs in $out"
Get-ChildItem $out | Format-Table Name, Length
