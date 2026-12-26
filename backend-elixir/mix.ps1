$ErrorActionPreference = "Stop"
Push-Location $PSScriptRoot
try {
    # Automatically load root .env secrets so local runs use strong CSPRNG keys
    $dotEnv = Join-Path $PSScriptRoot "..\.env"
    if (Test-Path $dotEnv) {
        Get-Content $dotEnv | ForEach-Object {
            $line = $_.Trim()
            if ($line -ne "" -and -not $line.StartsWith("#") -and $line.Contains("=")) {
                $idx = $line.IndexOf("=")
                $k = $line.Substring(0, $idx).Trim()
                $v = $line.Substring($idx + 1).Trim().Trim('"').Trim("'")
                if (-not [Environment]::GetEnvironmentVariable($k, "Process")) {
                    [Environment]::SetEnvironmentVariable($k, $v, "Process")
                }
            }
        }
    }

    $override = (Join-Path $PSScriptRoot "_otp28_override") -replace "\\", "/"
    if (Test-Path $override) {
        $ebins = Get-ChildItem -Path $override -Directory | ForEach-Object {
            "-pa $override/$($_.Name)/ebin"
        }
        $env:ERL_AFLAGS = ($ebins -join " ")
    }
    & "C:\ProgramData\chocolatey\lib\elixir\tools\bin\elixir.bat" "win_mix.exs" @args
} finally {
    Pop-Location
}
