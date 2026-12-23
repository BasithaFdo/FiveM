param(
    [string]$Root = (Join-Path $PSScriptRoot '..\lb-tablet'),
    [int]$Port = 4173
)

$ErrorActionPreference = 'Stop'
$resolvedRoot = [System.IO.Path]::GetFullPath((Resolve-Path -LiteralPath $Root).Path)
$rootPrefix = $resolvedRoot.TrimEnd('\', '/') + [System.IO.Path]::DirectorySeparatorChar
$workspaceRoot = [System.IO.Path]::GetFullPath((Split-Path -Parent $resolvedRoot))
$customAppsRoot = [System.IO.Path]::GetFullPath((Join-Path $workspaceRoot '[lb_custom_apps]'))
$customAppsPrefix = $customAppsRoot.TrimEnd('\', '/') + [System.IO.Path]::DirectorySeparatorChar

$contentTypes = @{
    '.css'  = 'text/css; charset=utf-8'
    '.html' = 'text/html; charset=utf-8'
    '.js'   = 'text/javascript; charset=utf-8'
    '.json' = 'application/json; charset=utf-8'
    '.jpeg' = 'image/jpeg'
    '.jpg'  = 'image/jpeg'
    '.mp3'  = 'audio/mpeg'
    '.otf'  = 'font/otf'
    '.png'  = 'image/png'
    '.svg'  = 'image/svg+xml'
    '.ttf'  = 'font/ttf'
    '.webp' = 'image/webp'
}

function Send-Response {
    param(
        [System.Net.Sockets.NetworkStream]$Stream,
        [int]$StatusCode,
        [string]$StatusText,
        [byte[]]$Body,
        [string]$ContentType = 'text/plain; charset=utf-8'
    )

    $headers = @(
        "HTTP/1.1 $StatusCode $StatusText"
        "Content-Type: $ContentType"
        "Content-Length: $($Body.Length)"
        'Cache-Control: no-store'
        'Connection: close'
        ''
        ''
    ) -join "`r`n"

    $headerBytes = [System.Text.Encoding]::ASCII.GetBytes($headers)
    $Stream.Write($headerBytes, 0, $headerBytes.Length)
    if ($Body.Length -gt 0) {
        $Stream.Write($Body, 0, $Body.Length)
    }
}

$listener = [System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Loopback, $Port)
$listener.Start()

Write-Host "LB Tablet preview is running at http://127.0.0.1:$Port/ui/dist/index.html"
Write-Host "Serving files from $resolvedRoot"
Write-Host 'Press Ctrl+C to stop.'

try {
    while ($true) {
        $client = $listener.AcceptTcpClient()
        try {
            $stream = $client.GetStream()
            $reader = [System.IO.StreamReader]::new(
                $stream,
                [System.Text.Encoding]::ASCII,
                $false,
                1024,
                $true
            )

            $requestLine = $reader.ReadLine()
            while (($line = $reader.ReadLine()) -ne $null -and $line -ne '') {
                # Consume request headers.
            }

            if ([string]::IsNullOrWhiteSpace($requestLine)) {
                continue
            }

            $requestParts = $requestLine.Split(' ')
            if ($requestParts.Length -lt 2 -or $requestParts[0] -ne 'GET') {
                $body = [System.Text.Encoding]::UTF8.GetBytes('Method not allowed')
                Send-Response -Stream $stream -StatusCode 405 -StatusText 'Method Not Allowed' -Body $body
                continue
            }

            $requestUri = [System.Uri]::new("http://127.0.0.1$($requestParts[1])")
            $relativePath = [System.Uri]::UnescapeDataString($requestUri.AbsolutePath).TrimStart('/')
            if ([string]::IsNullOrWhiteSpace($relativePath)) {
                $relativePath = 'ui/dist/index.html'
            }

            $servingRoot = $resolvedRoot
            $servingPrefix = $rootPrefix
            if ($relativePath.StartsWith('custom-apps/', [System.StringComparison]::OrdinalIgnoreCase)) {
                $relativePath = $relativePath.Substring('custom-apps/'.Length)
                $servingRoot = $customAppsRoot
                $servingPrefix = $customAppsPrefix
            }

            $relativePath = $relativePath.Replace('/', [System.IO.Path]::DirectorySeparatorChar)
            $candidatePath = [System.IO.Path]::GetFullPath((Join-Path $servingRoot $relativePath))
            $isInsideRoot = $candidatePath.Equals($servingRoot, [System.StringComparison]::OrdinalIgnoreCase) -or
                $candidatePath.StartsWith($servingPrefix, [System.StringComparison]::OrdinalIgnoreCase)

            if (-not $isInsideRoot) {
                $body = [System.Text.Encoding]::UTF8.GetBytes('Forbidden')
                Send-Response -Stream $stream -StatusCode 403 -StatusText 'Forbidden' -Body $body
                continue
            }

            if (Test-Path -LiteralPath $candidatePath -PathType Container) {
                $candidatePath = Join-Path $candidatePath 'index.html'
            }

            if (-not (Test-Path -LiteralPath $candidatePath -PathType Leaf)) {
                $body = [System.Text.Encoding]::UTF8.GetBytes('Not found')
                Send-Response -Stream $stream -StatusCode 404 -StatusText 'Not Found' -Body $body
                continue
            }

            $body = [System.IO.File]::ReadAllBytes($candidatePath)
            $extension = [System.IO.Path]::GetExtension($candidatePath).ToLowerInvariant()
            $contentType = if ($contentTypes.ContainsKey($extension)) {
                $contentTypes[$extension]
            } else {
                'application/octet-stream'
            }

            Send-Response -Stream $stream -StatusCode 200 -StatusText 'OK' -Body $body -ContentType $contentType
        } catch {
            if ($stream -and $stream.CanWrite) {
                $body = [System.Text.Encoding]::UTF8.GetBytes('Preview server error')
                Send-Response -Stream $stream -StatusCode 500 -StatusText 'Internal Server Error' -Body $body
            }
        } finally {
            if ($reader) {
                $reader.Dispose()
            }
            $client.Dispose()
        }
    }
} finally {
    $listener.Stop()
}
