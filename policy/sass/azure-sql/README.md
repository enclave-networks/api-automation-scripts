# Filter an Enclave Gateway Policy to provide a route to Azure SQL Database

Use this script to send Azure SQL Database traffic through an Enclave Gateway, so that the SQL server's firewall only needs to allow the Gateway's IP address.

Azure SQL can redirect a client to a second address after it first connects. That address can be anywhere in the region's Azure SQL ranges and is not looked up in DNS, so resolving the server's hostname does not find it. This script reads the ranges for one region from Microsoft's published [Azure IP Ranges and Service Tags](https://www.microsoft.com/en-us/download/details.aspx?id=56519) file and writes them to a Gateway Access Policy.

If your SQL server's connection policy is set to `Proxy`, clients are not redirected and you do not need this script. Add the region's [gateway IP address ranges](https://learn.microsoft.com/en-us/azure/azure-sql/database/connectivity-architecture#gateway-ip-addresses) to the policy instead.

## Setup

1. Setup an Enclave Gateway
2. Enable the Gateway to route traffic to any IP address, using `0.0.0.0/0`
3. Setup a disabled Gateway Access Policy just for Azure SQL, choose sender tags and the Enclave Gateway
4. Run this script to configure subnet filtering rules on the policy, then enable it. Without filtering rules the policy routes all traffic through the Gateway
5. Allow the Gateway's public IP address in the SQL server's firewall

The script does not create the policy. It must already exist, or the script stops without changing anything.

**The script replaces all subnet filtering rules on the policy**, so do not use a policy that also routes other traffic.

The ranges cover every Azure SQL server in the region, not only yours. Traffic to any of them will use the Gateway.

## Using this PowerShell script

```powershell
.\gateway-policy-azure-sql-update.ps1 -orgId <orgId> `
                                      -apiKey <apiKey> `
                                      -policyName <policyName> `
                                      -region <region> `
                                      -test
```

- `-policyName` must be the full name of the policy.
- `-region` is the Azure region of the SQL server, for example `EastUS`. An unknown region lists the available ones.
- `-apiKey` can be left out if the `ENCLAVE_API_KEY` environment variable is set.

Remove the `-test` argument to make the API call and change the Enclave policy configuration.

## Example

```powershell
.\gateway-policy-azure-sql-update.ps1 -orgId <orgId> `
                                      -apiKey <apiKey> `
                                      -policyName "Azure SQL" `
                                      -region EastUS `
                                      -test
```

## Scheduling

Microsoft updates the file weekly, and new ranges are not used in Azure for at least one week. Schedule this script to run at least once a week, from your RMM platform or as an Azure Function on a recurring timer. Use the platform's secrets management capability to safely provide your `<apiKey>` to the script.
