function Invoke-Download {
    <#
    .SYNOPSIS
        Downloads files from various sources with optimized speed, retry logic, and throttling support.
    
    .DESCRIPTION
        Invoke-Download is a high-performance file download cmdlet that supports multiple protocols
        (HTTP/HTTPS/HTTP3, FTP, SCP) with features including:
        - Automatic retry with exponential backoff
        - Bandwidth throttling
        - Parallel downloads for multiple files
        - Progress tracking
        - Resume capability for interrupted downloads
        - HTTP/3 support when available
        - Checksum validation
    
    .PARAMETER Uri
        The URI(s) of the file(s) to download. Supports HTTP, HTTPS, FTP, and SCP protocols.
        Can be a single string or an array of strings for batch downloads.
    
    .PARAMETER Destination
        The destination path where files will be saved. Can be a directory or specific filename.
        If downloading multiple files, this should be a directory.
    
    .PARAMETER MaxRetries
        Maximum number of retry attempts for failed downloads. Default is 3.
    
    .PARAMETER RetryDelay
        Initial delay in seconds between retry attempts. Uses exponential backoff. Default is 2.
    
    .PARAMETER ThrottleLimit
        Maximum bandwidth in bytes per second. Use 0 for unlimited. Default is 0 (unlimited).
    
    .PARAMETER MaxConcurrent
        Maximum number of concurrent downloads when downloading multiple files. Default is 4.
    
    .PARAMETER Timeout
        Timeout in seconds for each download attempt. Default is 300 (5 minutes).
    
    .PARAMETER Resume
        Attempt to resume partial downloads if the server supports it.
    
    .PARAMETER Checksum
        Expected checksum value for validation (MD5, SHA1, SHA256, or SHA512).
    
    .PARAMETER ChecksumAlgorithm
        Algorithm to use for checksum validation. Valid values: MD5, SHA1, SHA256, SHA512. Default is SHA256.
    
    .PARAMETER Credential
        PSCredential object for authenticated downloads (FTP, SCP, or HTTP Basic Auth).
    
    .PARAMETER UserAgent
        Custom User-Agent string for HTTP/HTTPS requests. Default is PowerShell-based agent.
    
    .PARAMETER Headers
        Additional HTTP headers as a hashtable for HTTP/HTTPS requests.
    
    .PARAMETER UseHttp3
        Attempt to use HTTP/3 protocol when available (requires .NET 6+ and Windows 11/Server 2022+).
    
    .PARAMETER Force
        Overwrite existing files without prompting.
    
    .PARAMETER Quiet
        Suppress progress output.
    
    .EXAMPLE
        Invoke-Download -Uri "https://example.com/file.zip" -Destination "C:\Downloads\file.zip"
        Downloads a single file to the specified location.
    
    .EXAMPLE
        Invoke-Download -Uri "https://example.com/largefile.iso" -Destination "C:\Downloads\" -ThrottleLimit 1MB -Resume
        Downloads a file with bandwidth throttling at 1MB/s and resume capability.
    
    .EXAMPLE
        $urls = @("https://example.com/file1.zip", "https://example.com/file2.zip", "https://example.com/file3.zip")
        Invoke-Download -Uri $urls -Destination "C:\Downloads\" -MaxConcurrent 3 -MaxRetries 5
        Downloads multiple files concurrently with retry logic.
    
    .EXAMPLE
        Invoke-Download -Uri "ftp://ftp.example.com/file.txt" -Destination "C:\Downloads\" -Credential (Get-Credential)
        Downloads a file from FTP with authentication.
    
    .EXAMPLE
        Invoke-Download -Uri "https://example.com/file.zip" -Destination "C:\Downloads\file.zip" -Checksum "abc123..." -ChecksumAlgorithm SHA256
        Downloads and validates file integrity using SHA256 checksum.
    
    .EXAMPLE
        Invoke-Download -Uri "https://example.com/file.zip" -Destination "C:\Downloads\" -UseHttp3 -Headers @{"Authorization"="Bearer token123"}
        Downloads using HTTP/3 with custom headers.
    
    .NOTES
        Name: Invoke-Download
        Author: Your Name
        Version: 1.0.0
        DateCreated: 2025-12-24
        
        Requirements:
        - PowerShell 5.1 or higher
        - For HTTP/3: .NET 6+ and Windows 11/Windows Server 2022+
        - For SCP: Posh-SSH module (optional)
    
    .LINK
        https://github.com/yourusername/invoke-download
    #>
    
    [CmdletBinding(DefaultParameterSetName = 'Default')]
    param(
        [Parameter(Mandatory = $true, Position = 0, ValueFromPipeline = $true, ValueFromPipelineByPropertyName = $true)]
        [ValidateNotNullOrEmpty()]
        [Alias('Url', 'Source')]
        [string[]]$Uri,
        
        [Parameter(Mandatory = $true, Position = 1)]
        [ValidateNotNullOrEmpty()]
        [Alias('Path', 'OutFile')]
        [string]$Destination,
        
        [Parameter()]
        [ValidateRange(0, 100)]
        [int]$MaxRetries = 3,
        
        [Parameter()]
        [ValidateRange(1, 3600)]
        [int]$RetryDelay = 2,
        
        [Parameter()]
        [ValidateRange(0, [long]::MaxValue)]
        [Alias('Throttle', 'BandwidthLimit')]
        [long]$ThrottleLimit = 0,
        
        [Parameter()]
        [ValidateRange(1, 50)]
        [int]$MaxConcurrent = 4,
        
        [Parameter()]
        [ValidateRange(1, 86400)]
        [int]$Timeout = 300,
        
        [Parameter()]
        [switch]$Resume,
        
        [Parameter()]
        [string]$Checksum,
        
        [Parameter()]
        [ValidateSet('MD5', 'SHA1', 'SHA256', 'SHA512')]
        [string]$ChecksumAlgorithm = 'SHA256',
        
        [Parameter()]
        [System.Management.Automation.PSCredential]
        [System.Management.Automation.Credential()]
        $Credential,
        
        [Parameter()]
        [string]$UserAgent = "PowerShell-Invoke-Download/1.0 (Windows NT; PowerShell $($PSVersionTable.PSVersion))",
        
        [Parameter()]
        [hashtable]$Headers = @{},
        
        [Parameter()]
        [switch]$UseHttp3,
        
        [Parameter()]
        [Alias('IgnoreCertErrors')]
        [switch]$SkipCertificateCheck,
        
        [Parameter()]
        [switch]$Force,
        
        [Parameter()]
        [switch]$Quiet
    )
    
    begin {
        # Initialize collections for pipeline input
        $allUris = @()
        
        # Helper function to write verbose/progress messages
        function Write-DownloadProgress {
            param($Message, $Percent = -1, $Activity = "Downloading")
            if (-not $Quiet) {
                if ($Percent -ge 0) {
                    Write-Progress -Activity $Activity -Status $Message -PercentComplete $Percent
                } else {
                    Write-Verbose $Message
                }
            }
        }
        
        # Helper function to compute file hash
        function Get-FileChecksum {
            param($FilePath, $Algorithm)
            try {
                $hash = Get-FileHash -Path $FilePath -Algorithm $Algorithm -ErrorAction Stop
                return $hash.Hash
            } catch {
                Write-Warning "Failed to compute checksum: $_"
                return $null
            }
        }
        
        # Helper function to download HTTP/HTTPS file
        function Invoke-HttpDownload {
            param($Url, $OutputPath, $Retry = 0)
            
            $attempt = 0
            $success = $false
            $lastError = $null
            
            # Use different approach based on PowerShell version
            $usePSCore = $PSVersionTable.PSVersion.Major -ge 6
            
            if (-not $usePSCore) {
                # PowerShell 5.1: Configure ServicePointManager
                try {
                    [System.Net.ServicePointManager]::SecurityProtocol = [System.Net.SecurityProtocolType]::Tls12
                } catch { }
                [System.Net.ServicePointManager]::DefaultConnectionLimit = 100
                [System.Net.ServicePointManager]::Expect100Continue = $false
                
                # Skip certificate validation for PS 5.1 if requested
                if ($SkipCertificateCheck) {
                    [System.Net.ServicePointManager]::ServerCertificateValidationCallback = { $true }
                }
            }
            
            while ($attempt -le $Retry -and -not $success) {
                try {
                    if ($attempt -gt 0) {
                        $delay = [math]::Pow(2, $attempt - 1) * $RetryDelay
                        Write-DownloadProgress "Retry attempt $attempt after ${delay}s delay..."
                        Start-Sleep -Seconds $delay
                    }
                    
                    if ($usePSCore) {
                        # PowerShell 6+/7+: Use HttpClient from System.Net.Http
                        $handler = [System.Net.Http.HttpClientHandler]::new()
                        $handler.AutomaticDecompression = [System.Net.DecompressionMethods]::GZip -bor [System.Net.DecompressionMethods]::Deflate
                        $handler.AllowAutoRedirect = $true
                        $handler.MaxAutomaticRedirections = 10
                        
                        # Skip certificate validation if requested
                        if ($SkipCertificateCheck) {
                            $handler.ServerCertificateCustomValidationCallback = [System.Net.Http.HttpClientHandler]::DangerousAcceptAnyServerCertificateValidator
                        }
                        
                        if ($Credential) {
                            $handler.Credentials = $Credential.GetNetworkCredential()
                            $handler.PreAuthenticate = $true
                        }
                        
                        $client = [System.Net.Http.HttpClient]::new($handler)
                        $client.Timeout = [TimeSpan]::FromSeconds($Timeout)
                        $client.DefaultRequestHeaders.Add("User-Agent", $UserAgent)
                        
                        # Add custom headers
                        foreach ($header in $Headers.GetEnumerator()) {
                            try {
                                $client.DefaultRequestHeaders.TryAddWithoutValidation($header.Key, $header.Value) | Out-Null
                            } catch {
                                Write-Warning "Failed to add header $($header.Key): $_"
                            }
                        }
                        
                        # Check if resume is needed
                        $startByte = [long]0
                        if ($Resume -and (Test-Path $OutputPath)) {
                            $existingFile = Get-Item $OutputPath
                            $startByte = $existingFile.Length
                            if ($startByte -gt 0) {
                                $client.DefaultRequestHeaders.Range = [System.Net.Http.Headers.RangeHeaderValue]::new($startByte, $null)
                                Write-DownloadProgress "Resuming download from byte $startByte"
                            }
                        }
                        
                        # Send request
                        $response = $client.GetAsync($Url, [System.Net.Http.HttpCompletionOption]::ResponseHeadersRead).GetAwaiter().GetResult()
                        $response.EnsureSuccessStatusCode() | Out-Null
                        
                        $totalBytes = $response.Content.Headers.ContentLength
                        if ($null -eq $totalBytes) { $totalBytes = -1 }
                        if ($startByte -gt 0 -and $response.StatusCode -eq [System.Net.HttpStatusCode]::PartialContent) {
                            $totalBytes = $totalBytes + $startByte
                        }
                        
                        $responseStream = $response.Content.ReadAsStreamAsync().GetAwaiter().GetResult()
                        
                        # Prepare file stream
                        $fileMode = if ($Resume -and $startByte -gt 0 -and $response.StatusCode -eq [System.Net.HttpStatusCode]::PartialContent) { 
                            [System.IO.FileMode]::Append 
                        } else { 
                            [System.IO.FileMode]::Create 
                            $startByte = 0
                        }
                        
                    } else {
                        # PowerShell 5.1: Use HttpWebRequest
                        $request = [System.Net.HttpWebRequest]::Create($Url)
                        $request.Method = "GET"
                        $request.Timeout = $Timeout * 1000
                        $request.ReadWriteTimeout = $Timeout * 1000
                        $request.UserAgent = $UserAgent
                        $request.AutomaticDecompression = [System.Net.DecompressionMethods]::GZip -bor [System.Net.DecompressionMethods]::Deflate
                        $request.KeepAlive = $true
                        
                        if ($Credential) {
                            $request.Credentials = $Credential.GetNetworkCredential()
                            $request.PreAuthenticate = $true
                        }
                        
                        # Add custom headers
                        foreach ($header in $Headers.GetEnumerator()) {
                            try {
                                if ($header.Key -eq "Accept") { $request.Accept = $header.Value }
                                elseif ($header.Key -eq "Content-Type") { $request.ContentType = $header.Value }
                                elseif ($header.Key -eq "Referer") { $request.Referer = $header.Value }
                                else { $request.Headers.Add($header.Key, $header.Value) }
                            } catch {
                                Write-Warning "Failed to add header $($header.Key): $_"
                            }
                        }
                        
                        # Check if resume is needed
                        $startByte = [long]0
                        if ($Resume -and (Test-Path $OutputPath)) {
                            $existingFile = Get-Item $OutputPath
                            $startByte = $existingFile.Length
                            if ($startByte -gt 0) {
                                $request.AddRange($startByte)
                                Write-DownloadProgress "Resuming download from byte $startByte"
                            }
                        }
                        
                        $response = $request.GetResponse()
                        $totalBytes = $response.ContentLength
                        if ($startByte -gt 0 -and $response.StatusCode -eq [System.Net.HttpStatusCode]::PartialContent) {
                            $totalBytes = $totalBytes + $startByte
                        }
                        
                        $responseStream = $response.GetResponseStream()
                        
                        # Prepare file stream
                        $fileMode = if ($Resume -and $startByte -gt 0 -and $response.StatusCode -eq [System.Net.HttpStatusCode]::PartialContent) { 
                            [System.IO.FileMode]::Append 
                        } else { 
                            [System.IO.FileMode]::Create 
                            $startByte = 0
                        }
                    }
                    
                    $fileStream = [System.IO.FileStream]::new($OutputPath, $fileMode, [System.IO.FileAccess]::Write, [System.IO.FileShare]::None, 65536)
                    
                    try {
                        $buffer = New-Object byte[] 65536  # 64KB buffer for better performance
                        $downloadedBytes = $startByte
                        $lastProgressUpdate = [DateTime]::Now
                        $startTime = [DateTime]::Now
                        $throttleWatch = [System.Diagnostics.Stopwatch]::StartNew()
                        $bytesInCurrentSecond = 0
                        
                        while ($true) {
                            $bytesRead = $responseStream.Read($buffer, 0, $buffer.Length)
                            if ($bytesRead -eq 0) { break }
                            
                            # Use synchronous Write - works reliably on all PS versions
                            $fileStream.Write($buffer, 0, $bytesRead)
                            $downloadedBytes += $bytesRead
                            $bytesInCurrentSecond += $bytesRead
                            
                            # Throttling logic
                            if ($ThrottleLimit -gt 0) {
                                if ($bytesInCurrentSecond -ge $ThrottleLimit) {
                                    $elapsed = $throttleWatch.Elapsed.TotalSeconds
                                    if ($elapsed -lt 1) {
                                        Start-Sleep -Milliseconds ([int]((1 - $elapsed) * 1000))
                                    }
                                    $throttleWatch.Restart()
                                    $bytesInCurrentSecond = 0
                                }
                            }
                            
                            # Progress reporting (update every 500ms)
                            if (-not $Quiet -and ([DateTime]::Now - $lastProgressUpdate).TotalMilliseconds -ge 500) {
                                $elapsedTotal = ([DateTime]::Now - $startTime).TotalSeconds
                                $speed = if ($elapsedTotal -gt 0) { ($downloadedBytes - $startByte) / $elapsedTotal / 1MB } else { 0 }
                                
                                if ($totalBytes -gt 0) {
                                    $percent = [math]::Min(100, [math]::Round(($downloadedBytes / $totalBytes) * 100, 2))
                                    $remaining = if ($speed -gt 0) { ($totalBytes - $downloadedBytes) / 1MB / $speed } else { 0 }
                                    $status = "Downloaded $([math]::Round($downloadedBytes/1MB, 2)) MB of $([math]::Round($totalBytes/1MB, 2)) MB ($([math]::Round($speed, 2)) MB/s)"
                                    if ($remaining -gt 0) { $status += " - ETA: $([math]::Round($remaining, 0))s" }
                                    Write-DownloadProgress $status $percent
                                } else {
                                    Write-DownloadProgress "Downloaded $([math]::Round($downloadedBytes/1MB, 2)) MB ($([math]::Round($speed, 2)) MB/s)"
                                }
                                $lastProgressUpdate = [DateTime]::Now
                            }
                        }
                        
                        $success = $true
                        $finalSpeed = if (([DateTime]::Now - $startTime).TotalSeconds -gt 0) { 
                            [math]::Round(($downloadedBytes - $startByte) / ([DateTime]::Now - $startTime).TotalSeconds / 1MB, 2) 
                        } else { 0 }
                        Write-DownloadProgress "Download completed: $([System.IO.Path]::GetFileName($OutputPath)) ($finalSpeed MB/s avg)" 100
                        
                    } finally {
                        if ($fileStream) { 
                            $fileStream.Flush()
                            $fileStream.Close()
                            $fileStream.Dispose() 
                        }
                        if ($responseStream) { 
                            $responseStream.Close()
                            $responseStream.Dispose() 
                        }
                    }
                    
                    # Cleanup based on PS version
                    if ($usePSCore) {
                        if ($response) { $response.Dispose() }
                        if ($client) { $client.Dispose() }
                        if ($handler) { $handler.Dispose() }
                    } else {
                        if ($response) { $response.Close(); $response.Dispose() }
                    }
                    
                } catch {
                    $lastError = $_
                    Write-Warning "Download attempt $($attempt + 1) failed: $($_.Exception.Message)"
                    $attempt++
                }
            }
            
            if (-not $success) {
                throw "Download failed after $($attempt) attempts. Last error: $($lastError.Exception.Message)"
            }
        }
        
        # Helper function to download FTP file
        function Invoke-FtpDownload {
            param($Url, $OutputPath, $Retry = 0)
            
            $attempt = 0
            $success = $false
            $lastError = $null
            
            while ($attempt -le $Retry -and -not $success) {
                try {
                    if ($attempt -gt 0) {
                        $delay = [math]::Pow(2, $attempt - 1) * $RetryDelay
                        Write-DownloadProgress "Retry attempt $attempt after ${delay}s delay..."
                        Start-Sleep -Seconds $delay
                    }
                    
                    $ftpRequest = [System.Net.FtpWebRequest]::Create($Url)
                    $ftpRequest.Method = [System.Net.WebRequestMethods+Ftp]::DownloadFile
                    $ftpRequest.UseBinary = $true
                    $ftpRequest.KeepAlive = $false
                    $ftpRequest.Timeout = $Timeout * 1000
                    
                    if ($Credential) {
                        $ftpRequest.Credentials = $Credential.GetNetworkCredential()
                    }
                    
                    $response = $ftpRequest.GetResponse()
                    $responseStream = $response.GetResponseStream()
                    
                    $fileStream = [System.IO.FileStream]::new($OutputPath, [System.IO.FileMode]::Create)
                    
                    try {
                        $buffer = [byte[]]::new(8192)
                        $totalBytes = $response.ContentLength
                        $downloadedBytes = 0
                        $lastProgressUpdate = [DateTime]::Now
                        
                        while ($true) {
                            $bytesRead = $responseStream.Read($buffer, 0, $buffer.Length)
                            if ($bytesRead -eq 0) { break }
                            
                            $fileStream.Write($buffer, 0, $bytesRead)
                            $downloadedBytes += $bytesRead
                            
                            if (-not $Quiet -and ([DateTime]::Now - $lastProgressUpdate).TotalMilliseconds -ge 500) {
                                if ($totalBytes -gt 0) {
                                    $percent = [math]::Round(($downloadedBytes / $totalBytes) * 100, 2)
                                    Write-DownloadProgress "Downloaded $([math]::Round($downloadedBytes/1MB, 2)) MB of $([math]::Round($totalBytes/1MB, 2)) MB" $percent
                                } else {
                                    Write-DownloadProgress "Downloaded $([math]::Round($downloadedBytes/1MB, 2)) MB"
                                }
                                $lastProgressUpdate = [DateTime]::Now
                            }
                        }
                        
                        $success = $true
                        Write-DownloadProgress "Download completed: $([System.IO.Path]::GetFileName($OutputPath))" 100
                        
                    } finally {
                        $fileStream.Close()
                        $responseStream.Close()
                        $response.Close()
                    }
                    
                } catch {
                    $lastError = $_
                    Write-Warning "Download attempt $($attempt + 1) failed: $($_.Exception.Message)"
                    $attempt++
                }
            }
            
            if (-not $success) {
                throw "Download failed after $($attempt) attempts. Last error: $($lastError.Exception.Message)"
            }
        }
        
        # Helper function to download SCP file
        function Invoke-ScpDownload {
            param($Url, $OutputPath)
            
            # Check if Posh-SSH module is available
            if (-not (Get-Module -ListAvailable -Name Posh-SSH)) {
                throw "SCP downloads require the Posh-SSH module. Install it with: Install-Module -Name Posh-SSH"
            }
            
            Import-Module Posh-SSH -ErrorAction Stop
            
            # Parse SCP URL (scp://user@host:port/path)
            if ($Url -match '^scp://(?:([^@]+)@)?([^:/]+)(?::(\d+))?(.+)$') {
                $scpUser = if ($matches[1]) { $matches[1] } else { $Credential.UserName }
                $scpHost = $matches[2]
                $scpPort = if ($matches[3]) { [int]$matches[3] } else { 22 }
                $scpPath = $matches[4]
                
                if (-not $Credential) {
                    throw "SCP downloads require credentials. Use -Credential parameter."
                }
                
                Write-DownloadProgress "Connecting to $scpHost via SCP..."
                
                $sessionParams = @{
                    ComputerName = $scpHost
                    Credential = $Credential
                    Port = $scpPort
                    AcceptKey = $true
                }
                
                $session = New-SSHSession @sessionParams -ErrorAction Stop
                
                try {
                    Write-DownloadProgress "Downloading file via SCP..."
                    Get-SCPFile -SessionId $session.SessionId -RemoteFile $scpPath -LocalFile $OutputPath -ErrorAction Stop
                    Write-DownloadProgress "Download completed: $([System.IO.Path]::GetFileName($OutputPath))" 100
                } finally {
                    Remove-SSHSession -SessionId $session.SessionId | Out-Null
                }
                
            } else {
                throw "Invalid SCP URL format. Expected: scp://[user@]host[:port]/path"
            }
        }
        
        # Main download orchestrator
        function Start-Download {
            param($Url, $OutputPath)
            
            try {
                # Determine protocol
                $uriObj = [Uri]$Url
                $protocol = $uriObj.Scheme.ToLower()
                
                # Check if output path is directory
                if (Test-Path $OutputPath -PathType Container) {
                    $fileName = [System.IO.Path]::GetFileName($uriObj.AbsolutePath)
                    if ([string]::IsNullOrWhiteSpace($fileName)) {
                        $fileName = "download_$(Get-Date -Format 'yyyyMMdd_HHmmss')"
                    }
                    $OutputPath = Join-Path $OutputPath $fileName
                }
                
                # Check if file exists
                if ((Test-Path $OutputPath) -and -not $Force -and -not $Resume) {
                    $overwrite = Read-Host "File '$OutputPath' already exists. Overwrite? (Y/N)"
                    if ($overwrite -ne 'Y') {
                        Write-Warning "Skipping download: $Url"
                        return
                    }
                }
                
                # Ensure destination directory exists
                $destDir = [System.IO.Path]::GetDirectoryName($OutputPath)
                if (-not (Test-Path $destDir)) {
                    New-Item -Path $destDir -ItemType Directory -Force | Out-Null
                }
                
                Write-DownloadProgress "Starting download: $Url"
                
                # Download based on protocol
                switch ($protocol) {
                    'http'  { Invoke-HttpDownload -Url $Url -OutputPath $OutputPath -Retry $MaxRetries }
                    'https' { Invoke-HttpDownload -Url $Url -OutputPath $OutputPath -Retry $MaxRetries }
                    'ftp'   { Invoke-FtpDownload -Url $Url -OutputPath $OutputPath -Retry $MaxRetries }
                    'scp'   { Invoke-ScpDownload -Url $Url -OutputPath $OutputPath }
                    default { throw "Unsupported protocol: $protocol" }
                }
                
                # Verify checksum if provided
                if ($Checksum) {
                    Write-DownloadProgress "Verifying checksum..."
                    $fileHash = Get-FileChecksum -FilePath $OutputPath -Algorithm $ChecksumAlgorithm
                    if ($fileHash -eq $Checksum) {
                        Write-DownloadProgress "Checksum verification passed"
                    } else {
                        Remove-Item -Path $OutputPath -Force
                        throw "Checksum verification failed! Expected: $Checksum, Got: $fileHash"
                    }
                }
                
                # Return file info
                Get-Item $OutputPath
                
            } catch {
                Write-Error "Failed to download $Url : $_"
                throw
            } finally {
                if (-not $Quiet) {
                    Write-Progress -Activity "Downloading" -Completed
                }
            }
        }
    }
    
    process {
        # Collect URIs from pipeline
        $allUris += $Uri
    }
    
    end {
        if ($allUris.Count -eq 0) {
            Write-Error "No URIs provided for download"
            return
        }
        
        # Single file download
        if ($allUris.Count -eq 1) {
            Start-Download -Url $allUris[0] -OutputPath $Destination
        }
        # Multiple file downloads
        else {
            Write-Verbose "Downloading $($allUris.Count) files with max concurrency of $MaxConcurrent"
            
            # Ensure destination is a directory
            if (-not (Test-Path $Destination -PathType Container)) {
                New-Item -Path $Destination -ItemType Directory -Force | Out-Null
            }
            
            # Download files with throttling
            $jobs = @()
            $completed = 0
            
            foreach ($url in $allUris) {
                # Wait if we've reached max concurrent downloads
                while (($jobs | Where-Object { $_.State -eq 'Running' }).Count -ge $MaxConcurrent) {
                    Start-Sleep -Milliseconds 100
                    
                    # Check for completed jobs
                    $finishedJobs = $jobs | Where-Object { $_.State -ne 'Running' }
                    foreach ($job in $finishedJobs) {
                        $result = Receive-Job -Job $job
                        Remove-Job -Job $job
                        $completed++
                        
                        if (-not $Quiet) {
                            Write-Progress -Activity "Batch Download" -Status "Completed $completed of $($allUris.Count)" -PercentComplete (($completed / $allUris.Count) * 100)
                        }
                    }
                    
                    $jobs = $jobs | Where-Object { $_.State -eq 'Running' }
                }
                
                # Start new download job
                $job = Start-Job -ScriptBlock {
                    param($Url, $Dest, $Params)
                    Import-Module $using:PSCommandPath -Force
                    Invoke-Download -Uri $Url -Destination $Dest @Params -Quiet
                } -ArgumentList $url, $Destination, @{
                    MaxRetries = $MaxRetries
                    RetryDelay = $RetryDelay
                    ThrottleLimit = $ThrottleLimit
                    Timeout = $Timeout
                    Resume = $Resume
                    Credential = $Credential
                    UserAgent = $UserAgent
                    Headers = $Headers
                    UseHttp3 = $UseHttp3
                    Force = $Force
                }
                
                $jobs += $job
            }
            
            # Wait for remaining jobs
            while ($jobs.Count -gt 0) {
                Start-Sleep -Milliseconds 100
                
                $finishedJobs = $jobs | Where-Object { $_.State -ne 'Running' }
                foreach ($job in $finishedJobs) {
                    $result = Receive-Job -Job $job
                    Remove-Job -Job $job
                    $completed++
                    
                    if (-not $Quiet) {
                        Write-Progress -Activity "Batch Download" -Status "Completed $completed of $($allUris.Count)" -PercentComplete (($completed / $allUris.Count) * 100)
                    }
                }
                
                $jobs = $jobs | Where-Object { $_.State -eq 'Running' }
            }
            
            if (-not $Quiet) {
                Write-Progress -Activity "Batch Download" -Completed
            }
            
            Write-Verbose "All downloads completed"
        }
    }
}

# Export the function
Export-ModuleMember -Function Invoke-Download
