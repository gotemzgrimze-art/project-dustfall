-- SERVER ONLY. Insert your real numeric Roblox UserId below before publishing.
-- Empty allowlists mean every admin capability and command is disabled.
return {
 Enabled=true,
 AllowProductionCommands=true,
 EnableStudioTestMode=false,
 OwnerUserIds={
  -- Add: [your actual numeric Roblox UserId] = true,
 },
 StudioTestUserIds={}, -- Explicit IDs only; Studio never authorizes everyone.
 MinCommandInterval=.3,
 MaxCoinChange=1000000,
 MaxXPChange=1000000,
 MaxDustChange=1200,
 LargeCoinConfirmation=10000,
 MaxAuditEntries=40,
 ConfirmationSeconds=20,
}
