$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot

Push-Location $repoRoot
try {
    git lfs install --local
    if ($LASTEXITCODE -ne 0) {
        throw "Git LFS initialization failed (exit code $LASTEXITCODE)."
    }
    git lfs pull --include=3rdparty.zip
    if ($LASTEXITCODE -ne 0) {
        throw "Git LFS download failed (exit code $LASTEXITCODE)."
    }

    # The archive already contains a top-level 3rdparty directory.
    Expand-Archive .\3rdparty.zip -DestinationPath . -Force

    # Shared FFmpeg includes the headers, MSVC import libraries, and DLLs.
    if (-not (Test-Path .\3rdparty\ffmpeg -PathType Container)) {
        $url = "https://github.com/GyanD/codexffmpeg/releases/download/7.1.1/ffmpeg-7.1.1-full_build-shared.zip"
        if (-not (Test-Path .\ffmpeg-sdk.zip -PathType Leaf)) {
            Invoke-WebRequest $url -OutFile .\ffmpeg-sdk.zip
        }

        $expected = "9F28727E8B472A04C1D2E520AAA425DCA82721B995139B35710091130EA6E699"
        if ((Get-FileHash .\ffmpeg-sdk.zip -Algorithm SHA256).Hash -ne $expected) {
            throw "FFmpeg archive checksum mismatch. Remove ffmpeg-sdk.zip and retry."
        }

        Expand-Archive .\ffmpeg-sdk.zip -DestinationPath .\3rdparty -Force
        Move-Item .\3rdparty\ffmpeg-7.1.1-full_build-shared .\3rdparty\ffmpeg
    }

    # CMake 4 removed the compatibility level used by bundled SDL packages.
    cmake -S . -B build64 -G "Visual Studio 17 2022" -A x64 `
        "-DCMAKE_PREFIX_PATH=$(Join-Path $repoRoot '3rdparty')" `
        -DCMAKE_LIBRARY_ARCHITECTURE=x64 `
        "-DCMAKE_POLICY_VERSION_MINIMUM=3.5"
    if ($LASTEXITCODE -ne 0) {
        throw "CMake configuration failed (exit code $LASTEXITCODE)."
    }

    New-Item -ItemType Directory -Path .\full_game -Force | Out-Null
    cmake --build build64 --config Release --target mc2 mc2res_64
    if ($LASTEXITCODE -ne 0) {
        throw "CMake build failed (exit code $LASTEXITCODE)."
    }

    # Supply runtime DLLs beside the automatically copied executable.
    Copy-Item .\3rdparty\lib\x64\*.dll .\full_game\
    Copy-Item .\3rdparty\ffmpeg\bin\*.dll .\full_game\
    Copy-Item .\build64\out\res\Release\mc2res_64.dll .\full_game\
}
finally {
    Pop-Location
}