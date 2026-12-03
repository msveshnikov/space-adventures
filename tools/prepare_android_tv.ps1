# Android TV: puts the TV manifest overlay (banner, no touchscreen required) and the 320x180 banner into the Godot
# Gradle template (android/build, not in git). Run once after (re)installing the template, before exporting
# "Android" (APK) or "Android Play" (AAB). Graphics: python tools/play_store.py
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
$template = Join-Path $projectRoot 'android/build'
if (!(Test-Path -LiteralPath (Join-Path $template 'build.gradle'))) {
    throw 'Install the Android Gradle build template in Godot (Project > Install Android Build Template) first.'
}
$overlay = Join-Path $projectRoot 'store/android_tv'
$flavor = Join-Path $template 'src/standard'
$drawable = Join-Path $flavor 'res/drawable-xhdpi'
[IO.Directory]::CreateDirectory($drawable) | Out-Null
Copy-Item -LiteralPath (Join-Path $overlay 'AndroidManifest.xml') -Destination $flavor
Copy-Item -LiteralPath (Join-Path $overlay 'tv_banner.png') -Destination $drawable
Write-Host "Android TV overlay -> $flavor"
