if EUI_CLIENT_BLOCKED then return end; setfenv(1, EUI_ENV) -- 3.3.5a: client gate + private compat env (EllesmereUI\Compat\Compat_Env.lua)
-- Removed: the Resource Bars Advanced per-spec mode was retired in favor of
-- the shared Spec Overrides system (spec groups + editing-as). Legacy
-- advancedSpecs data migrates via EllesmereUI.MigrateRBAdvancedProfile
-- (EllesmereUI_Migration.lua) and survives in rb.advancedSpecsBackup.
-- This file is no longer referenced by the TOC and is safe to delete.
