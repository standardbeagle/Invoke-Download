@{
    # Script module or binary module file associated with this manifest.
    RootModule = 'Invoke-Download.psm1'
    
    # Version number of this module.
    ModuleVersion = '1.0.0'
    
    # Supported PSEditions
    CompatiblePSEditions = @('Desktop', 'Core')
    
    # ID used to uniquely identify this module
    GUID = 'a3f5c2d1-7b8e-4a9c-8f1d-2e4a6b8c9d0f'
    
    # Author of this module
    Author = 'Your Name'
    
    # Company or vendor of this module
    CompanyName = 'Unknown'
    
    # Copyright statement for this module
    Copyright = '(c) 2025. All rights reserved.'
    
    # Description of the functionality provided by this module
    Description = 'High-performance file download cmdlet with support for HTTP/HTTPS/HTTP3, FTP, and SCP protocols. Features include parallel downloads, automatic retry with exponential backoff, bandwidth throttling, resume capability, checksum validation, and comprehensive progress tracking.'
    
    # Minimum version of the PowerShell engine required by this module
    PowerShellVersion = '5.1'
    
    # Modules that must be imported into the global environment prior to importing this module
    # RequiredModules = @()
    
    # Assemblies that must be loaded prior to importing this module
    # RequiredAssemblies = @()
    
    # Functions to export from this module, for best performance, do not use wildcards and do not delete the entry
    FunctionsToExport = @('Invoke-Download')
    
    # Cmdlets to export from this module, for best performance, do not use wildcards and do not delete the entry
    CmdletsToExport = @()
    
    # Variables to export from this module
    VariablesToExport = @()
    
    # Aliases to export from this module, for best performance, do not use wildcards and do not delete the entry
    AliasesToExport = @()
    
    # Private data to pass to the module specified in RootModule/ModuleToProcess
    PrivateData = @{
        PSData = @{
            # Tags applied to this module to help with discovery
            Tags = @('Download', 'HTTP', 'HTTPS', 'HTTP3', 'FTP', 'SCP', 'Parallel', 'Retry', 'Throttle', 'Resume', 'Checksum')
            
            # A URL to the license for this module.
            # LicenseUri = ''
            
            # A URL to the main website for this project.
            # ProjectUri = ''
            
            # ReleaseNotes of this module
            ReleaseNotes = @'
# Version 1.0.0
- Initial release
- Support for HTTP, HTTPS, FTP, and SCP protocols
- HTTP/3 support (requires .NET 6+ and Windows 11/Server 2022+)
- Automatic retry with exponential backoff
- Bandwidth throttling
- Parallel downloads for multiple files
- Resume capability for interrupted downloads
- Checksum validation (MD5, SHA1, SHA256, SHA512)
- Comprehensive progress tracking
- Pipeline support
- Custom headers and authentication support
'@
            
            # Prerelease string of this module
            # Prerelease = ''
            
            # External dependent modules of this module
            # ExternalModuleDependencies = @()
        }
    }
    
    # HelpInfo URI of this module
    # HelpInfoURI = ''
    
    # Default prefix for commands exported from this module
    # DefaultCommandPrefix = ''
}
