Param(
    [Parameter(Mandatory=$true)]
    [string]$orgId,

    [Parameter()]
    [string]$apiKey = "",

    [Parameter(Mandatory=$true)]
    [string]$policyName,

    [Parameter(Mandatory=$true)]
    [string]$region,

    [Parameter()]
    [switch]$test = $false
)

$ErrorActionPreference = "Stop"

if ($apiKey -eq "") {
    $apiKey = $env:ENCLAVE_API_KEY
}

if ($apiKey -eq "") {
    Write-Error "No API key provided; either specify the 'apiKey' argument, or set the ENCLAVE_API_KEY environment variable."
    return;
}

$headers = @{Authorization = "Bearer $apiKey"}
$contentType = "application/json";

# Microsoft publishes the ranges as a dated file whose URL changes with each release,
# so the current URL has to be read from the download page.
$downloadPageUrl = "https://www.microsoft.com/en-us/download/details.aspx?id=56519"
$downloadPage = Invoke-WebRequest -Uri $downloadPageUrl -UseBasicParsing

if ($downloadPage.Content -notmatch 'https://download\.microsoft\.com/[^"''\\\s]+/ServiceTags_Public_\d+\.json') {
    Write-Error "Could not find the Azure IP ranges file on $downloadPageUrl."
    return;
}

$jsonUrl = $Matches[0]

Write-Host "Using $jsonUrl"

$serviceTags = Invoke-RestMethod -Uri $jsonUrl -Method Get

# Accept the region as "East US" or "EastUS".
$tagName = "Sql." + ($region -replace '\s', '')
$tag = $serviceTags.values | Where-Object { $_.name -eq $tagName }

if (-not $tag) {
    $regions = ($serviceTags.values.name | Where-Object { $_ -like "Sql.*" }) -replace '^Sql\.', ''
    Write-Error "No Azure SQL ranges found for region '$region'. Available regions: $($regions -join ', ')"
    return;
}

# IPv4 only.
$subnets = @($tag.properties.addressPrefixes | Where-Object { $_ -notmatch ':' } | Select-Object -Unique | ForEach-Object {
    @{
        ipRange = $_
        description = "Azure SQL ($($tag.name))"
    }
})

# A gateway policy with no ranges is unfiltered, so never write an empty list.
if ($subnets.Count -eq 0) {
    Write-Error "$($tag.name) contains no IPv4 ranges; policy not changed."
    return;
}

$search = [uri]::EscapeDataString($policyName)
$response = Invoke-RestMethod -ContentType $contentType -Method Get -Uri "https://api.enclave.io/org/$orgId/policies?include_disabled=true&search=$search" -Headers $headers;

# The API search matches partial names. This script replaces every range on the policy,
# so require the full name to avoid overwriting a different one.
$policies = @($response.items | Where-Object { $_.description -eq $policyName })

if ($policies.Count -eq 0) {
    Write-Error "No policies found with name $policyName."
    return;
}
elseif ($policies.Count -gt 1) {
    Write-Error "Multiple policies found with name $policyName; please rename one of them."
    return;
}

$policyId = $policies[0].id;

Write-Host "Found policy $policyName with id $policyId."

$policyPatch = @{
    "gatewayAllowedIpRanges" = $subnets
} | ConvertTo-Json

if ($test)
{
    Write-Host "Test mode enabled; not updating policy."
    Write-Host "Would have updated policy $policyId with the following patch:"
    Write-Host $policyPatch
}
else
{
    Invoke-RestMethod -ContentType $contentType -Method Patch -Uri "https://api.enclave.io/org/$orgId/policies/$policyId" -Headers $headers -Body $policyPatch | Out-Null

    Write-Host "Updated policy with $($subnets.Count) IP ranges."
}
