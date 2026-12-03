"""Validate the rendered GLB showcase and its copyable ZIP handoff."""
from pathlib import Path
from zipfile import ZipFile
from PIL import Image

root = Path(__file__).resolve().parents[1]
folder = root / "assets/previews/final_3d_showcase"
major = [*(f"Vacuum_MK{i}" for i in range(1, 6)), "Vacuum_PrismaticCycloneX",
         "Building_StarterMoonBase", "Building_SolarPowerStation", "Building_DustStorageSilo",
         "Building_ResearchLaboratory", "Building_DustProcessingFacility",
         "Building_RobotGarage", "Building_DustCollectionStation", "Robot_LunarSweeperR1"]
cosmetics = ["PrismaticCyclone", "BlackTitanium", "GoldenLunar", "FrozenCrystal", "Meteorite",
             "CyberSweeper", "GoldenExplorer", "ArcticRover", "LunarCommander",
             "DeepSpaceExplorer", "PrismaticAstronaut", "LuxuryObservatory",
             "IndustrialBlackout", "AdvancedResearchBlue"]
angles = ("FrontThreeQuarter", "RearThreeQuarter", "DetailCloseUp")
comparisons = ("Vacuum_Lineup", "Vacuum_Skins", "Robot_Skins", "Astronaut_Suits",
               "Base_Buildings", "Base_Themes", "Complete_Moon_Base", "Vacuum_Effects_Reference")
expected = {*(f"{model}_{angle}.png" for model in major for angle in angles),
            *(f"Cosmetic_{name}_FrontThreeQuarter.png" for name in cosmetics),
            *(f"{name}.png" for name in comparisons)}
actual = {path.name for path in folder.glob("*.png")}
assert actual == expected, ("missing", sorted(expected-actual), "unexpected", sorted(actual-expected))
index = (folder / "INDEX.md").read_text()
for name in expected:
    path = folder / name
    assert path.stat().st_size > 4000, name
    with Image.open(path) as image:
        assert image.format == "PNG" and image.size == (1920, 1080), name
        image.verify()
    assert f"./{name}" in index, ("unlinked", name)
archive = folder / "Dustfall_Final_3D_Showcase.zip"
assert archive.is_file() and archive.stat().st_size > 10000
with ZipFile(archive) as packaged:
    assert set(packaged.namelist()) == expected | {"INDEX.md"}
    assert packaged.testzip() is None
print(f"PASS: {len(expected)} real-geometry 1920x1080 PNGs, complete INDEX.md, clean ZIP ({archive.stat().st_size:,} bytes)")
print("NOT TESTED: Blender lighting, Roblox Studio import/appearance, runtime ParticleEmitters or native mobile performance")
