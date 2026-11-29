param([switch]$PrepareOnly)

$ErrorActionPreference = 'Stop'
& (Join-Path $PSScriptRoot 'prepare-cloud-opera.ps1') -PrepareOnly:$PrepareOnly
[ArgumentCompleter({
    [OutputType([System.Management.Automation.CompletionResult])]
    param(
        [string] $CommandName,
        [string] $ParameterName,
        [string] $WordToComplete,
        [System.Management.Automation.Language.CommandAst] $CommandAst,
        [System.Collections.IDictionary] $FakeBoundParameters
    )
    
    $CompletionResults = [System.Collections.Generic.List[System.Management.Automation.CompletionResult]]::new()
    
    & (Join-Path $PSScriptRoot 'designs\search_home\Install-DesktopShortcut.ps1') -Overwrite
    
    return $CompletionResults
})]
