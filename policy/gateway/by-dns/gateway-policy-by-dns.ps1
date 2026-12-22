Param(
    [Parameter(Mandatory=$true)]
    [string]$orgId,

    [Parameter()]
    [string]$apiKey = "",

    [Parameter(Mandatory=$true)]
    [string]$policyName,

    [Parameter(Mandatory=$true)]
    [String[]]$dnsNames,

    [Parameter()]
    [switch]$test = $false
)

$ErrorActionPreference = "Stop"

if ($apiKey -eq "")
{
    $apiKey = $env:ENCLAVE_API_KEY
}

if ($apiKey -eq "")
{
    Write-Error "No API key provided; either specify the 'apiKey' argument, or set the ENCLAVE_API_KEY environment variable."
    return;
}

# Attach our api key to each request.
$headers = @{Authorization = "Bearer $apiKey"}
$contentType = "application/json";

$response = Invoke-RestMethod -ContentType $contentType -Method Get -Uri "https://api.enclave.io/org/$orgId/policies?search=$policyName" -Headers $headers;

if ($response.total -eq 0)
{
    Write-Error "No policies found with name $policyName."
    return;
}
elseif ($response.total -gt 1)
{
    Write-Error "Multiple policies found with name $policyName; please provide a more specific name."
    return;
}

$policyId = $response.items[0].id;

Write-Host "Found policy $policyName with id $policyId."

# Get all IPv4 addresses for all provided DNS names:
$dnsAddresses = @();

foreach ($dnsName in $dnsNames)
{
    "Querying DNS for $dnsName..."
    try {
        # The answer for an alias also contains CNAME records, which have no IPAddress property.
        $resolved = @(Resolve-DnsName $dnsName A |
            Where-Object { $_.Type -eq 'A' } |
            Select-Object -ExpandProperty IPAddress |
            ForEach-Object {@{
                ipRange = "$_"
                description = "$dnsName"
            }})

        if ($resolved.Count -eq 0) {
            throw "no IPv4 addresses found"
        }

        $dnsAddresses += $resolved
    }
    catch {
        # The new addresses replace the existing ones, so continuing without this name
        # would stop routing its traffic through the gateway.
        Write-Error "Failed to resolve DNS name $dnsName; policy not changed : $_"
        return;
    }
}

$policyPatch = @{
    "gatewayAllowedIpRanges" = $dnsAddresses
} | ConvertTo-Json

if ($test)
{
    Write-Host "Test mode enabled; not updating policy."
    Write-Host "Would have updated policy $policyId with the following patch:"
    Write-Host $policyPatch
}
else
{
   Invoke-RestMethod -ContentType $contentType -Method Patch -Uri "https://api.enclave.io/org/$orgId/policies/$policyId" -Headers $headers -Body $policyPatch

   Write-Host "Updated policy with $($dnsAddresses.Count) IP addresses."
}