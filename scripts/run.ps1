# Build nazo-os, susun FAT tree untuk ESP, lalu boot di QEMU.
#
# Padanan Windows dari scripts/run.sh.
$ErrorActionPreference = "Stop"

$Root = Split-Path -Parent $PSScriptRoot
Set-Location $Root

$rustc = Get-Command rustc -ErrorAction SilentlyContinue
if (-not $rustc -or -not ((& rustc --version) -match "nightly")) {
    throw "A nightly Rust toolchain is required (the limine crate uses nightly features). Use rustup, or run from 'nix develop'."
}

$Target = "x86_64-unknown-none"
$LimineVersion = if ($env:LIMINE_VERSION) { $env:LIMINE_VERSION } else { "12.11.3" }
$LimineCache = Join-Path $Root ".cache/limine/$LimineVersion"
$Release = if ($env:RELEASE) { $env:RELEASE } else { "1" }

$CargoFlags = @()
$OutDir = "debug"
if ($Release -eq "1") {
    $CargoFlags += "--release"
    $OutDir = "release"
}

function Build-Project {
    Write-Host "==> building kernel and user programs ($OutDir)"
    cargo build -p kernel -p user --target $Target @CargoFlags
    if ($LASTEXITCODE -ne 0) { throw "cargo build failed" }
}

function Find-Limine {
    if ($env:LIMINE_DIR -and (Test-Path (Join-Path $env:LIMINE_DIR "BOOTX64.EFI"))) {
        return $env:LIMINE_DIR
    }
    $candidates = @(
        $LimineCache,
        (Join-Path $Root "boot/limine"),
        "C:\Program Files\limine"
    )
    foreach ($dir in $candidates) {
        if (Test-Path (Join-Path $dir "BOOTX64.EFI")) { return $dir }
    }
    return $null
}

function Fetch-Limine {
    $url = "https://github.com/limine-bootloader/limine/releases/download/v$LimineVersion/limine-binary.zip"
    Write-Host "==> downloading Limine $LimineVersion"
    New-Item -ItemType Directory -Force -Path $LimineCache | Out-Null
    $zip = Join-Path $env:TEMP "limine-$LimineVersion.zip"
    Invoke-WebRequest -Uri $url -OutFile $zip
    Expand-Archive -Path $zip -DestinationPath $LimineCache -Force
    $inner = Get-ChildItem -Path $LimineCache -Directory | Select-Object -First 1
    if ($inner) {
        Get-ChildItem -Path $inner.FullName -Force | Move-Item -Destination $LimineCache -Force
        Remove-Item -Recurse -Force $inner.FullName
    }
    Remove-Item -Force $zip
}

function Find-Ovmf {
    if ($env:OVMF_CODE -and (Test-Path $env:OVMF_CODE)) { return $env:OVMF_CODE }
    $qemu = (Get-Command qemu-system-x86_64).Source
    $candidates = @(
        (Join-Path (Split-Path $qemu) "share\edk2-x86_64-code.fd"),
        "C:\Program Files\qemu\share\edk2-x86_64-code.fd",
        "C:\Program Files\qemu\share\OVMF_CODE.fd"
    )
    foreach ($path in $candidates) {
        if (Test-Path $path) { return $path }
    }
    return $null
}

function New-Image {
    $limine = Find-Limine
    if (-not $limine) {
        Fetch-Limine
        $limine = Find-Limine
    }
    if (-not $limine) { throw "Limine not found; set LIMINE_DIR" }

    Write-Host "==> assembling esp/"
    if (Test-Path esp) { Remove-Item -Recurse -Force esp }
    New-Item -ItemType Directory -Force -Path "esp/EFI/BOOT", "esp/boot/nazo" | Out-Null
    Copy-Item (Join-Path $limine "BOOTX64.EFI") "esp/EFI/BOOT/BOOTX64.EFI"
    Copy-Item "boot/limine.conf" "esp/limine.conf"
    Copy-Item "target/$Target/$OutDir/kernel" "esp/boot/nazo/kernel"
    Copy-Item "target/$Target/$OutDir/init" "esp/boot/nazo/init"
    Copy-Item "target/$Target/$OutDir/sh" "esp/boot/nazo/sh"

    # Driver FAT QEMU harus bisa menyentuh file.
    Get-ChildItem -Path esp -Recurse -Force -File | ForEach-Object { $_.IsReadOnly = $false }
}

function Run-Qemu {
    $ovmf = Find-Ovmf
    if (-not $ovmf) { throw "OVMF firmware not found; set OVMF_CODE" }

    $qemuArgs = @(
        "-m", "512M",
        "-drive", "if=pflash,format=raw,readonly=on,file=$ovmf",
        "-drive", "format=raw,file=fat:rw:esp"
    )
    if ($env:QEMU_ARGS) {
        $qemuArgs += ($env:QEMU_ARGS -split '\s+')
    } else {
        $qemuArgs += @("-serial", "stdio", "-no-reboot")
    }

    Write-Host "==> running QEMU (Ctrl+C to quit)"
    & qemu-system-x86_64 @qemuArgs
}

$Command = if ($args.Count -gt 0) { $args[0] } else { "run" }
switch ($Command) {
    "build" { Build-Project }
    "run" { Build-Project; New-Image; Run-Qemu }
    "clean" { Remove-Item -Recurse -Force -ErrorAction SilentlyContinue esp, ".cache/limine" }
    default {
        Write-Host "usage: ./scripts/run.ps1 [run|build|clean]"
        exit 1
    }
}
