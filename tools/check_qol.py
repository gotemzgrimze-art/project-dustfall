"""Focused integration checks for the QoL pass; Roblox UI/inputs still need Studio."""
import argparse
from pathlib import Path
import subprocess

parser=argparse.ArgumentParser()
parser.add_argument('--luau-dir',type=Path,required=True)
args=parser.parse_args()
root=Path(__file__).resolve().parents[1]
read=lambda path:(root/path).read_text()

vacuum=read('src/vacuum/server/Vacuum.server.luau')
progression=read('src/vacuum/server/ProgressionService.luau')
for key in ('StorageFull','RegionLocked','AlreadyClean','AimAtDust','ProfileLoading'):
    assert key in progression
for key in ('StorageFull','AlreadyClean','AimAtDust','ProfileLoading'):
    assert f'Progression.feedback(player,"{key}")' in vacuum
assert 'Progression.locked(player,index,required)' in vacuum
assert 'Inventory.room(player)<=0' in vacuum and 'player:GetAttribute("CleaningReady")~=true' in vacuum
assert '3 and priority<=' in progression

settings=read('src/moon/shared/SettingsModel.luau')
preferences=read('src/moon/client/ClientPreferences.luau')
camera=read('src/moon/client/PlanetCameraController.luau')
audio=read('src/moon/client/AudioSettingsController.luau')
hud=read('src/moon/client/LiquidGlassHUD.luau')
for key in ('MusicVolume','EffectsVolume','UIScale','CameraSensitivity','ReducedMotion','NextUnlockVisible'):
    assert key in settings and key in hud
assert 'GetDataStore' not in preferences and 'Preferences.get("CameraSensitivity")' in camera
assert 'SoundGroup' in audio and 'DustfallLocalMusic' in audio and 'DustfallLocalEffects' in audio
assert 'self.interfaceScale.Scale=scale' in hud and 'UDim2.fromScale(1/scale,1/scale)' in hud

progression_ui=read('src/moon/client/ProgressionUIController.luau')
unlock_defs=read('src/vacuum/shared/ProgressionUnlocks.luau')
assert 'Unlocks.Regions' in progression_ui and 'EquipmentDefinitions).Ordered' in progression_ui
assert 'BaseConfig).Buildings' in progression_ui and 'Levels.threshold(nextItem.level)' in progression_ui
assert 'item.Prerequisites' in progression_ui and 'NextUnlockVisible' in progression_ui

waypoint=read('src/moon/client/MoonMapController.luau')
landmarks=read('src/dust/shared/MapLandmarks.luau')
assert 'function Controller:markHome()' in waypoint and 'Enum.KeyCode.H' in waypoint
assert 'marker.Mine and (marker.Kind=="Base" or marker.Kind=="Site")' in waypoint
assert 'self:destination(marker)' in waypoint and 'teleport' not in waypoint.lower()
assert 'add("Base","Base","FloorCollision")' in landmarks

shop=read('src/moon/client/EquipmentShop.luau')
shop_model=read('src/vacuum/shared/EquipmentShopModel.luau')
assert 'Model.compare(effective(Definitions.ById[self.selected]),effective(Definitions.ById[equippedId]))' in shop
assert 'BaseConfig.handheldCapacity(item.Capacity,silo)' in shop
assert 'item.Price' in shop and 'item.MinLevel' in shop and 'item.Capacity' in shop and 'item.Rate' in shop and 'item.Radius' in shop
assert 'self.awaiting[item.Id]' in shop and 'local action=record.state.action' in shop and 'FireServer(action,item.Id)' in shop
assert 'NEED %d MORE COINS' in shop_model and 'Shop.compare' in shop_model

base=read('src/base/server/BaseConstructionService.luau')
pad_ui=read('src/base/client/Base.client.luau')
assert 'NEED %d MORE COINS' in base and 'REQUIRES LEVEL %d' in base and 'REQUIRES "..requirementName(key)' in base
assert 'definition.Price-coins' in pad_ui and 'REQUIRES "..missing' in pad_ui and 'plot.busy' in base

for spec in ('qol_models','quality_feel'):
    subprocess.run([str(args.luau_dir/'luau'),str(root/f'tests/{spec}.spec.luau')],check=True)
print('PASS: production integrations for authoritative vacuum reasons, profile settings, unlock indicator, home waypoint, shop comparison and blocked construction are present')
