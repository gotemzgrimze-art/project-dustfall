"""Production geometry for the panoramic archive and exposed processing plant."""
import math
import numpy as np
import trimesh
from build_vacuum import torus, tube


def ring(b, name, radius, y, color, center=(0, 0)):
    mesh = torus(radius, .16, 64 if b.high else 32, 8 if b.high else 4,
                 'y', (center[0], y, center[1]))
    b._mat(mesh, color)
    b.parts.append((name, mesh))


def lab(b):
    b.cyl('ResearchLab_Foundation', 13.7, .9, (0, .5, 0), 'Navy')
    b.cyl('ResearchLab_Floor', 13, .35, (0, 1.15, 0), 'White')
    # Twelve-sided panoramic shell, with an open entrance in the forward sector.
    for i in range(12):
        angle = i * math.tau / 12
        if i == 9:
            continue
        x, z = 12 * math.cos(angle), 12 * math.sin(angle)
        rotation = (0, 90 - math.degrees(angle), 0)
        for name, height, y, depth, color in (
            ('ResearchLab_SillArmor', 2.0, 2.35, .55, 'White'),
            ('ResearchLab_CurvedBlueGlass', 6.5, 6.6, .14, 'Glass'),
            ('ResearchLab_UpperArmor', 1.4, 10.6, .6, 'White'),
            ('ResearchLab_CyanWindowBand', .12, 9.9, .65, 'Cyan'),
        ):
            b.box(name, (6.25, height, depth), (x, y, z), color, rotation)
        a = angle + math.pi / 12
        px, pz = 12.4 * math.cos(a), 12.4 * math.sin(a)
        b.cyl('ResearchLab_StructuralColumn', .23, 10, (px, 6.4, pz), 'Navy')
        b.box('ResearchLab_SafetyFoot', (.7, .3, .7), (px, 1.7, pz), 'Orange')
    for y in (1.5, 11.4):
        ring(b, 'ResearchLab_PerimeterTrim', 12.7, y, 'Metal')
    # Door leaves are shown parked beside a six-stud clear opening.
    for side in (-1, 1):
        b.box('ResearchLab_Door', (2.4, 8.2, .3), (side * 4.4, 5.5, -12), 'White')
        b.box('ResearchLab_DoorGlass', (1.7, 4.5, .12), (side * 4.4, 6.5, -12.2), 'Glass')
        b.box('ResearchLab_EntranceJamb', (.35, 9.8, .8), (side * 3, 6, -12.3), 'Navy')
        b.box('ResearchLab_DoorAccent', (.08, 8, .1), (side * 2.78, 5.6, -12.75), 'Cyan')
    b.box('ResearchLab_DoorHeader', (7, 1.2, 1.1), (0, 10.5, -12.3), 'White')
    b.box('ResearchLab_EntranceStep', (6, .25, 3), (0, 1, -13), 'Metal')
    b.box('ResearchLab_ArchiveSign', (4.5, .6, .1), (0, 10.6, -12.9), 'Navy')
    # Low lens-shaped roof and a raised scientific observatory crown.
    for radius, y, height, color in ((13, 11.7, .5, 'Navy'), (12.6, 12.1, .35, 'White'),
                                    (10.8, 12.5, .35, 'White'), (7.8, 12.9, .35, 'White')):
        b.cyl('ResearchLab_Roof', radius, height, (0, y, 0), color)
    b.cyl('ResearchLab_ObservatoryGlass', 3.8, 1.4, (0, 13.7, 0), 'Glass')
    ring(b, 'ResearchLab_ObservatoryRim', 4, 14.5, 'Cyan')
    for x in (-7, 7):
        b.box('ResearchLab_VentBase', (3, .8, 3), (x, 12.9, 3), 'Navy')
        for z in (2.2, 2.7, 3.2, 3.7):
            b.box('ResearchLab_VentSlat', (2.5, .12, .18), (x, 13.35, z), 'Metal')
    b.cyl('ResearchLab_Antenna', .12, 4, (-7, 15, 4), 'Metal')
    b.cyl('ResearchLab_AntennaBeacon', .3, .35, (-7, 17.1, 4), 'Cyan')
    b.cyl('ResearchLab_Telescope', .65, 3, (6, 14, 4), 'White', 'z')
    b.cyl('ResearchLab_TelescopeLens', .52, .1, (6, 14, 2.45), 'Cyan', 'z')
    b.cyl('ResearchLab_HoloTable', 3.8, .65, (0, 3, 0), 'Navy')
    b.cyl('ResearchLab_TableSupport', 1.3, 1.6, (0, 2, 0), 'White')
    ring(b, 'ResearchLab_TableEmitter', 3.3, 3.4, 'Cyan')
    globe = trimesh.creation.icosphere(subdivisions=3 if b.high else 2, radius=1.5)
    globe.apply_translation((0, 5.5, 0)); b._mat(globe, 'Glass')
    b.parts.append(('ResearchLab_Hologram', globe))
    for x in (-7, 7):
        b.box('ResearchLab_Workstation', (3.5, 1, 2), (x, 2.7, 3), 'White')
        b.box('ResearchLab_Terminal', (3, 2, .2), (x, 4.1, 3.7), 'Navy', (-18, 0, 0))
        b.box('ResearchLab_TerminalDisplay', (2.6, 1.5, .1), (x, 4.1, 3.5), 'Cyan', (-18, 0, 0))
    b.cyl('ResearchLab_SampleChamber', 1.3, 3.5, (-7, 3.5, -3), 'Glass')
    for y in (1.8, 5.3):
        b.cyl('ResearchLab_ChamberRing', 1.5, .3, (-7, y, -3), 'Orange')
    b.cyl('ResearchLab_SampleCore', .5, 1.7, (-7, 3.2, -3), 'Metal')


def processing(b):
    b.cyl('Processing_Foundation', 16, .9, (0, .5, 0), 'Navy')
    b.box('Processing_Floor', (29, .4, 25), (0, 1.15, 0), 'Metal')
    # External centrifuge keeps its clear chamber and rotor fully visible.
    b.cyl('Processing_CentrifugeShell', 5.7, 1.4, (0, 2.1, 0), 'Navy')
    glass = tube(5.2, .12, 8, 64 if b.high else 32, 'y', (0, 6.8, 0))
    glass.merge_vertices(); glass.fix_normals(); b._mat(glass, 'Glass'); b.parts.append(('Processing_CentrifugeGlass', glass))
    b.cyl('Processing_CentrifugeRotor', 3.7, .6, (0, 5, 0), 'Metal')
    b.cyl('Processing_RotorHub', 1, 7, (0, 6.4, 0), 'Orange')
    for a in range(0, 360, 60):
        t = math.radians(a)
        b.box('Processing_RotorBlade', (3.1, .25, .6), (2.3*math.cos(t), 6, 2.3*math.sin(t)), 'Metal', (0, -a, 18))
        b.cyl('Processing_SupportColumn', .25, 10, (5.6*math.cos(t), 6.4, 5.6*math.sin(t)), 'Navy')
    for y in (2.8, 10.8):
        ring(b, 'Processing_CentrifugeRing', 5.4, y, 'Orange')
    b.cyl('Processing_CentrifugeCap', 5.6, .7, (0, 11.4, 0), 'White')
    b.cyl('Processing_DriveMotor', 2.2, 2.5, (0, 13, 0), 'Navy')
    ring(b, 'Processing_DriveLight', 2.25, 13.9, 'Cyan')
    # Filter towers, elbow routes, pumps, and transparent output vessels.
    for side in (-1, 1):
        x = side * 9
        b.cyl('Processing_FilterHousing', 2.1, 9, (x, 6, 5), 'White')
        for y in (2, 4, 8, 10):
            ring(b, 'Processing_FilterClamp', 2.15, y, 'Navy', (x, 5))
        b.cyl('Processing_IntakePipe', .45, 8, (side*7, 7.5, 0), 'Metal', 'z')
        b.cyl('Processing_PipeRiser', .45, 6, (side*7, 4.5, -4), 'Metal')
        for z in (-3, 0, 3):
            b.cyl('Processing_PipeCoupler', .62, .3, (side*7, 7.5, z), 'Orange', 'z')
        b.cyl('Processing_Pump', 1.2, 3, (x, 2.5, -4), 'Navy', 'z')
        b.cyl('Processing_OutputVessel', 1.8, 4.5, (side*11, 3.7, -7), 'Glass')
        for y in (1.5, 6):
            b.cyl('Processing_OutputCap', 1.95, .4, (side*11, y, -7), 'White')
        for y in (3, 4, 5):
            b.box('Processing_PressureScale', (.6, .08, .1), (side*11, y, -8.81), 'Cyan')
    b.box('Processing_ConveyorBase', (10, .8, 3.7), (0, 2, -9), 'Navy')
    b.box('Processing_ConveyorBelt', (9, .12, 3), (0, 2.5, -9), 'Dark')
    for x in range(-4, 5):
        b.cyl('Processing_ConveyorRoller', .2, 3, (x, 2.8, -9), 'Metal', 'z')
    for z in (-10.8, -7.2):
        b.box('Processing_ConveyorGuard', (10, .3, .2), (0, 3, z), 'Orange')
    b.box('Processing_Terminal', (5, 3.2, .5), (0, 3.5, -13), 'Navy')
    b.box('Processing_TerminalDisplay', (4.4, 2, .12), (0, 3.8, -13.32), 'Cyan')
    b.box('Processing_MainSign', (8, 2, .4), (0, 10, -6), 'Navy')
    for x in range(-3, 4):
        b.box('Processing_StatusBar', (.5, .3 + (x+3)*.15, .1), (x, 10, -6.3), 'Cyan')
