if EUI_CLIENT_BLOCKED then return end; setfenv(1, EUI_ENV) -- 3.3.5a: client gate + private compat env (EllesmereUI\Compat\Compat_Env.lua)
-------------------------------------------------------------------------------
--  EllesmereUI_FirstInstall.lua
--
--  The first-install module picker is retired: the first-run setup wizard
--  (EllesmereUI_SetupWizard.lua) asks for the modules now, as its first step,
--  and owns the first-install gate and its handshake
--  (EllesmereUI._firstInstallPending, EllesmereUIDB.firstInstallPopupShown).
--
--  The picker's public entry point stays for callers outside this file: it
--  opens the wizard from its first step. The wizard is suite-only, so in a
--  standalone build (which still bundles this file) it does nothing.
-------------------------------------------------------------------------------
local EllesmereUI = _G.EllesmereUI
if not EllesmereUI then return end

function EllesmereUI.ShowFirstInstallPopup()
    local W = EllesmereUI._SetupWizard
    if W and W.Show then return W.Show() end
end
