using Eevo.Core;
using Eevo.Gameplay;
using UnityEditor;
using UnityEditor.SceneManagement;
using UnityEngine;
using UnityEngine.Rendering;
using UnityEngine.Rendering.Universal;
using UnityEngine.SceneManagement;

namespace Eevo.Editor
{
    /// <summary>
    /// Code-first Editor Builder producing materials, URP VolumeProfile, lighting rig,
    /// human-scale D-100 playground geometry, EEVO-03 rig, grapple rings, and 0.0g chamber
    /// so Unity generates 100% genuine .meta GUIDs with zero hand-authored scene YAML.
    /// </summary>
    public static class EevoPrototypeBuilder
    {
        private const string RootDir = "Assets/_Eevo/Generated";
        private const string MaterialsDir = RootDir + "/Materials";
        private const string ProfilesDir = RootDir + "/Profiles";
        private const string ScenesDir = RootDir + "/Scenes";
        private const string ScenePath = ScenesDir + "/VerticalSlice_Playground.unity";
        private const string VolumeProfilePath = ProfilesDir + "/Eevo_URP_Profile.asset";

        [MenuItem("Eevo/Build Vertical Slice Prototype")]
        public static void BuildAll()
        {
            EnsureFolder("Assets", "_Eevo");
            EnsureFolder("Assets/_Eevo", "Generated");
            EnsureFolder(RootDir, "Materials");
            EnsureFolder(RootDir, "Profiles");
            EnsureFolder(RootDir, "Scenes");

            MaterialSet mats = CreateOrUpdateMaterials();
            VolumeProfile profile = CreateOrUpdateVolumeProfile();

            Scene scene = EditorSceneManager.NewScene(NewSceneSetup.EmptyScene, NewSceneMode.Single);
            scene.name = "VerticalSlice_Playground";

            SetupAtmosphereAndLighting(profile, out Light keyLight);
            BuildBackgroundLayers(mats);
            BuildHumanScaleEntryAndParryDeck(mats, out TestHazardLauncher turret);
            BuildThreeStateWallArena(mats);
            BuildGrappleSpringBay(mats);
            BuildZeroGravityChamber(mats, out RoomEnvZone zeroGZone);

            EevoController player = BuildEevoPlayer(mats, new Vector3(-14.0f, 1.3f, 0.0f));
            BuildCameraRig(player);

            var bootstrapGo = new GameObject("VerticalSliceBootstrap");
            var bootstrap = bootstrapGo.AddComponent<VerticalSliceBootstrap>();
            bootstrap.Configure(player, turret, keyLight, zeroGZone);

            EditorSceneManager.MarkSceneDirty(scene);
            EditorSceneManager.SaveScene(scene, ScenePath);
            RegisterSceneInBuildSettings(ScenePath);
            AssetDatabase.SaveAssets();
            AssetDatabase.Refresh();

            if (GraphicsSettings.defaultRenderPipeline == null)
            {
                Debug.LogWarning("[EevoBuilder] GraphicsSettings.defaultRenderPipeline is null. Assign a URP Asset in Project Settings > Graphics for ACES/Bloom.");
            }
            else
            {
                Debug.Log($"[EevoBuilder] Built and registered {ScenePath} cleanly.");
            }
        }

        private sealed class MaterialSet
        {
            public Material Porcelain;
            public Material ObsidianGold;
            public Material IronBall;
            public Material ScarfCinnabar;
            public Material CopperRing;
            public Material ParryGlow;
            public Material DeckSteel;
            public Material BackgroundTruss;
            public Material BrittleCeramic;
            public Material OrangeBounce;
            public Material HazardBounce;
            public Material MagneticRail;
            public Material BrassAnchor;
            public Material ZeroGGlass;
            public Material SkylightShaft;
            public Material CyanLamp;
        }

        private static MaterialSet CreateOrUpdateMaterials()
        {
            return new MaterialSet
            {
                Porcelain = MakeLit("Mat_PorcelainIvory", new Color(0.95f, 0.93f, 0.87f), 0.12f, 0.78f, new Color(0.18f, 0.16f, 0.12f)),
                ObsidianGold = MakeLit("Mat_ObsidianGold", new Color(0.12f, 0.11f, 0.14f), 0.75f, 0.85f, new Color(0.85f, 0.62f, 0.18f)),
                IronBall = MakeLit("Mat_IronBall", new Color(0.16f, 0.17f, 0.20f), 0.85f, 0.55f, Color.black),
                ScarfCinnabar = MakeLit("Mat_ScarfCinnabar", new Color(0.76f, 0.18f, 0.15f), 0.15f, 0.35f, new Color(0.32f, 0.08f, 0.04f)),
                CopperRing = MakeLit("Mat_CopperRing", new Color(0.84f, 0.56f, 0.26f), 0.88f, 0.68f, new Color(0.20f, 0.10f, 0.02f)),
                ParryGlow = MakeUnlit("Mat_ParryGlow", new Color(1.0f, 0.88f, 0.42f, 0.85f), transparent: true, additive: true),
                DeckSteel = MakeLit("Mat_DeckSlateTeal", new Color(0.14f, 0.21f, 0.26f), 0.45f, 0.42f, Color.black),
                BackgroundTruss = MakeLit("Mat_ArkTruss", new Color(0.08f, 0.13f, 0.17f), 0.35f, 0.32f, Color.black),
                BrittleCeramic = MakeLit("Mat_BrittleCeramic", new Color(0.68f, 0.58f, 0.46f), 0.10f, 0.30f, new Color(0.16f, 0.10f, 0.04f)),
                OrangeBounce = MakeLit("Mat_OrangeBounce", new Color(0.96f, 0.44f, 0.12f), 0.25f, 0.65f, new Color(0.75f, 0.28f, 0.04f)),
                HazardBounce = MakeLit("Mat_HazardBounce", new Color(0.86f, 0.16f, 0.22f), 0.50f, 0.55f, new Color(0.65f, 0.08f, 0.12f)),
                MagneticRail = MakeLit("Mat_MagneticRail", new Color(0.18f, 0.44f, 0.78f), 0.80f, 0.70f, new Color(0.12f, 0.46f, 0.90f)),
                BrassAnchor = MakeLit("Mat_BrassAnchor", new Color(0.88f, 0.68f, 0.28f), 0.92f, 0.72f, new Color(0.32f, 0.22f, 0.05f)),
                ZeroGGlass = MakeUnlit("Mat_ZeroGGlass", new Color(0.24f, 0.72f, 0.92f, 0.14f), transparent: true, additive: false),
                SkylightShaft = MakeUnlit("Mat_SkylightShaft", new Color(1.0f, 0.82f, 0.48f, 0.12f), transparent: true, additive: true),
                CyanLamp = MakeUnlit("Mat_CyanLamp", new Color(0.32f, 0.86f, 1.0f, 1.0f), transparent: false, additive: false)
            };
        }

        private static Material MakeLit(string name, Color baseColor, float metallic, float smoothness, Color emission)
        {
            string path = $"{MaterialsDir}/{name}.mat";
            Shader shader = Shader.Find("Universal Render Pipeline/Lit") ?? Shader.Find("Standard");
            Material mat = AssetDatabase.LoadAssetAtPath<Material>(path);
            if (mat == null)
            {
                mat = new Material(shader);
                AssetDatabase.CreateAsset(mat, path);
            }
            else
            {
                mat.shader = shader;
            }

            if (mat.HasProperty("_BaseColor")) mat.SetColor("_BaseColor", baseColor);
            if (mat.HasProperty("_Color")) mat.SetColor("_Color", baseColor);
            if (mat.HasProperty("_Metallic")) mat.SetFloat("_Metallic", metallic);
            if (mat.HasProperty("_Smoothness")) mat.SetFloat("_Smoothness", smoothness);
            if (mat.HasProperty("_Glossiness")) mat.SetFloat("_Glossiness", smoothness);

            if (emission.maxColorComponent > 0.01f && mat.HasProperty("_EmissionColor"))
            {
                mat.EnableKeyword("_EMISSION");
                mat.SetColor("_EmissionColor", emission);
            }

            EditorUtility.SetDirty(mat);
            return mat;
        }

        private static Material MakeUnlit(string name, Color color, bool transparent, bool additive)
        {
            string path = $"{MaterialsDir}/{name}.mat";
            Shader shader = Shader.Find("Universal Render Pipeline/Unlit") ?? Shader.Find("Sprites/Default") ?? Shader.Find("Standard");
            Material mat = AssetDatabase.LoadAssetAtPath<Material>(path);
            if (mat == null)
            {
                mat = new Material(shader);
                AssetDatabase.CreateAsset(mat, path);
            }
            else
            {
                mat.shader = shader;
            }

            if (mat.HasProperty("_BaseColor")) mat.SetColor("_BaseColor", color);
            if (mat.HasProperty("_Color")) mat.SetColor("_Color", color);

            if (transparent)
            {
                if (mat.HasProperty("_Surface")) mat.SetFloat("_Surface", 1.0f);
                if (mat.HasProperty("_Blend")) mat.SetFloat("_Blend", additive ? 2.0f : 0.0f);
                if (mat.HasProperty("_SrcBlend")) mat.SetInt("_SrcBlend", (int)BlendMode.SrcAlpha);
                if (mat.HasProperty("_DstBlend")) mat.SetInt("_DstBlend", (int)(additive ? BlendMode.One : BlendMode.OneMinusSrcAlpha));
                if (mat.HasProperty("_ZWrite")) mat.SetInt("_ZWrite", 0);
                mat.renderQueue = (int)RenderQueue.Transparent;
                mat.EnableKeyword("_SURFACE_TYPE_TRANSPARENT");
            }

            EditorUtility.SetDirty(mat);
            return mat;
        }

        private static VolumeProfile CreateOrUpdateVolumeProfile()
        {
            if (AssetDatabase.LoadAssetAtPath<VolumeProfile>(VolumeProfilePath) != null)
            {
                AssetDatabase.DeleteAsset(VolumeProfilePath);
            }

            var profile = ScriptableObject.CreateInstance<VolumeProfile>();
            AssetDatabase.CreateAsset(profile, VolumeProfilePath);

            var tonemapping = profile.Add<Tonemapping>(true);
            tonemapping.mode.Override(TonemappingMode.ACES);
            AssetDatabase.AddObjectToAsset(tonemapping, profile);

            var bloom = profile.Add<Bloom>(true);
            bloom.threshold.Override(1.05f);
            bloom.intensity.Override(0.45f);
            bloom.scatter.Override(0.65f);
            AssetDatabase.AddObjectToAsset(bloom, profile);

            var vignette = profile.Add<Vignette>(true);
            vignette.intensity.Override(0.24f);
            vignette.smoothness.Override(0.45f);
            AssetDatabase.AddObjectToAsset(vignette, profile);

            var colorAdj = profile.Add<ColorAdjustments>(true);
            colorAdj.postExposure.Override(0.15f);
            colorAdj.contrast.Override(8.0f);
            colorAdj.saturation.Override(10.0f);
            AssetDatabase.AddObjectToAsset(colorAdj, profile);

            EditorUtility.SetDirty(profile);
            return profile;
        }

        private static void SetupAtmosphereAndLighting(VolumeProfile profile, out Light keyLight)
        {
            RenderSettings.ambientMode = AmbientMode.Flat;
            RenderSettings.ambientLight = new Color(0.20f, 0.27f, 0.34f, 1.0f);
            RenderSettings.fog = true;
            RenderSettings.fogMode = FogMode.ExponentialSquared;
            RenderSettings.fogColor = new Color(0.05f, 0.10f, 0.14f, 1.0f);
            RenderSettings.fogDensity = 0.014f;

            var keyGo = new GameObject("KeyLight_WarmSkylight");
            keyGo.transform.rotation = Quaternion.Euler(38.0f, -26.0f, 0.0f);
            keyLight = keyGo.AddComponent<Light>();
            keyLight.type = LightType.Directional;
            keyLight.color = new Color(1.0f, 0.90f, 0.74f, 1.0f);
            keyLight.intensity = 1.65f;
            keyLight.shadows = LightShadows.Soft;

            CreatePointLight("FillLight_EntryWarm", new Vector3(-12.5f, 7.5f, -4.5f), new Color(1.0f, 0.80f, 0.52f), 14.0f, 24.0f);
            CreatePointLight("FillLight_ArenaTeal", new Vector3(11.0f, 6.5f, -4.0f), new Color(0.42f, 0.78f, 1.0f), 10.0f, 20.0f);
            CreatePointLight("FillLight_ZeroGCyan", new Vector3(29.0f, 6.0f, -3.5f), new Color(0.32f, 0.88f, 1.0f), 12.0f, 22.0f);

            var volumeGo = new GameObject("GlobalVolume_URP");
            var volume = volumeGo.AddComponent<Volume>();
            volume.isGlobal = true;
            volume.priority = 1.0f;
            volume.profile = profile;
        }

        private static void BuildBackgroundLayers(MaterialSet mats)
        {
            var bgRoot = new GameObject("Background_ArkDepth");

            // Distant concentric ring trusses (G+E hard-edged geometry with warm Ori skylight shafts).
            BuildArcRing(bgRoot.transform, "OuterArkRing", new Vector3(6.0f, 4.0f, 22.0f), 26.0f, 1.4f, 28, mats.BackgroundTruss);
            BuildArcRing(bgRoot.transform, "InnerArkRing", new Vector3(6.0f, 4.0f, 16.0f), 16.5f, 0.9f, 24, mats.BackgroundTruss);

            for (int i = -2; i <= 5; i++)
            {
                float x = i * 7.2f;
                var rib = CreateBox(bgRoot.transform, $"ArkRib_{i}", new Vector3(x, 6.0f, 11.5f), new Vector3(1.1f, 26.0f, 1.2f), mats.BackgroundTruss, withCollider: false);
                rib.transform.rotation = Quaternion.Euler(0.0f, 0.0f, -4.5f);
            }

            // Warm volumetric skylight beams slanted across the playable Z = 0 corridor.
            float[] beamXs = { -11.5f, 2.5f, 16.8f, 28.5f };
            for (int i = 0; i < beamXs.Length; i++)
            {
                var beam = CreateBox(bgRoot.transform, $"SkylightShaft_{i}", new Vector3(beamXs[i], 8.5f, 6.5f), new Vector3(3.4f, 22.0f, 0.1f), mats.SkylightShaft, withCollider: false);
                beam.transform.rotation = Quaternion.Euler(0.0f, 0.0f, 18.0f);
            }
        }

        private static void BuildHumanScaleEntryAndParryDeck(MaterialSet mats, out TestHazardLauncher turret)
        {
            var root = new GameObject("Zone1_HumanScaleEntry_And_ParryLane");

            // Main flat floor (Y = 0 top surface).
            CreateSurfaceBox(root.transform, "EntryAndParryDeck", new Vector3(-6.0f, -0.6f, 0.0f), new Vector3(24.0f, 1.2f, 4.5f), mats.DeckSteel, SurfaceType.Solid);

            // D-100: Giant human staircase climbing left-side balcony (1 step = 1.0u ≈ 20cm).
            for (int s = 0; s < 5; s++)
            {
                float stepH = EevoConfig.HumanStepHeightUnits;
                float stepD = EevoConfig.HumanStepDepthUnits;
                float x = -17.0f - (s * stepD);
                float yTop = (s + 1) * stepH;
                CreateSurfaceBox(
                    root.transform,
                    $"HumanStep_{s + 1}",
                    new Vector3(x, yTop * 0.5f, 0.0f),
                    new Vector3(stepD, yTop, 4.2f),
                    mats.DeckSteel,
                    SurfaceType.Solid);
            }

            // D-100: Towering human safety railing framing the miniature EEVO-03 silhouette (background Z=+1.95).
            float railH = EevoConfig.HumanRailingHeightUnits;
            CreateBox(root.transform, "HumanRailing_TopBar", new Vector3(-11.0f, railH, 1.95f), new Vector3(14.0f, 0.36f, 0.36f), mats.CopperRing, withCollider: false);
            for (int p = 0; p < 5; p++)
            {
                float px = -17.0f + p * 3.0f;
                CreateBox(root.transform, $"HumanRailing_Post_{p}", new Vector3(px, railH * 0.5f, 1.95f), new Vector3(0.28f, railH, 0.28f), mats.CopperRing, withCollider: false);
            }

            // D-100: Oversized human valve handwheel (3.2u diameter) mounted on backdrop wall.
            var wheelRoot = new GameObject("HumanValveHandwheel");
            wheelRoot.transform.SetParent(root.transform, false);
            wheelRoot.transform.position = new Vector3(-10.8f, 3.3f, 2.0f);
            float wheelRadius = EevoConfig.HumanHandwheelDiameterUnits * 0.5f;
            BuildArcRing(wheelRoot.transform, "WheelRim", Vector3.zero, wheelRadius, 0.24f, 16, mats.ScarfCinnabar);
            for (int sp = 0; sp < 4; sp++)
            {
                var spoke = CreateBox(wheelRoot.transform, $"WheelSpoke_{sp}", Vector3.zero, new Vector3(wheelRadius * 2.0f, 0.20f, 0.20f), mats.CopperRing, withCollider: false);
                spoke.transform.localRotation = Quaternion.Euler(0.0f, 0.0f, sp * 45.0f);
            }

            // Target turret at X=4.8 firing swallowable bolts (LB -> D-60) & unparryable ground waves (D-87).
            var turretGo = new GameObject("TestHazardTurret");
            turretGo.transform.SetParent(root.transform, false);
            turretGo.transform.position = new Vector3(4.8f, 0.0f, 0.0f);

            CreateBox(turretGo.transform, "TurretBase", new Vector3(0.0f, 1.0f, 0.0f), new Vector3(1.4f, 2.0f, 1.4f), mats.BrassAnchor, withCollider: false);
            CreateBox(turretGo.transform, "TurretBarrel", new Vector3(-0.9f, 1.05f, 0.0f), new Vector3(0.8f, 0.5f, 0.5f), mats.IronBall, withCollider: false);

            var boltMuzzle = new GameObject("BoltMuzzle").transform;
            boltMuzzle.SetParent(turretGo.transform, false);
            boltMuzzle.localPosition = new Vector3(-1.45f, 1.05f, 0.0f);

            var waveOrigin = new GameObject("WaveOrigin").transform;
            waveOrigin.SetParent(turretGo.transform, false);
            waveOrigin.localPosition = new Vector3(-1.35f, 0.36f, 0.0f);

            turret = turretGo.AddComponent<TestHazardLauncher>();
            turret.ConfigureOrigins(boltMuzzle, waveOrigin);
        }

        private static void BuildThreeStateWallArena(MaterialSet mats)
        {
            var root = new GameObject("Zone2_ThreeStateWalls_And_MagnetRail");

            // Floor segment + D-40 safe flat buffer behind hazard bounce wall.
            CreateSurfaceBox(root.transform, "ArenaFloor", new Vector3(10.5f, -0.6f, 0.0f), new Vector3(9.0f, 1.2f, 4.5f), mats.DeckSteel, SurfaceType.Solid);

            // BRITTLE breakable barrier.
            CreateSurfaceBox(root.transform, "BrittleWall", new Vector3(7.6f, 1.4f, 0.0f), new Vector3(0.9f, 2.8f, 2.4f), mats.BrittleCeramic, SurfaceType.Brittle);

            // ORANGE_BOUNCE angled bumpers (D-71 speed + Iron Ball gated).
            var orangeLow = CreateSurfaceBox(root.transform, "OrangeBounce_Low", new Vector3(11.6f, 2.2f, 0.0f), new Vector3(2.8f, 0.7f, 2.4f), mats.OrangeBounce, SurfaceType.OrangeBounce, bounceSpeed: 18.0f);
            orangeLow.transform.rotation = Quaternion.Euler(0.0f, 0.0f, 28.0f);

            var orangeHigh = CreateSurfaceBox(root.transform, "OrangeBounce_High", new Vector3(9.5f, 5.2f, 0.0f), new Vector3(2.6f, 0.65f, 2.4f), mats.OrangeBounce, SurfaceType.OrangeBounce, bounceSpeed: 17.5f);
            orangeHigh.transform.rotation = Quaternion.Euler(0.0f, 0.0f, -24.0f);

            // HAZARD_BOUNCE crimson forced-parry test wall (D-63).
            CreateSurfaceBox(root.transform, "HazardBounceWall", new Vector3(14.1f, 1.7f, 0.0f), new Vector3(0.85f, 3.4f, 2.4f), mats.HazardBounce, SurfaceType.HazardBounce, bounceSpeed: 17.0f);

            // MAGNETIC ceiling rail (RT/U hold clamps & walks along rail).
            CreateSurfaceBox(root.transform, "MagneticCeilingRail", new Vector3(10.5f, 7.1f, 0.0f), new Vector3(8.2f, 0.75f, 2.8f), mats.MagneticRail, SurfaceType.Magnetic);
        }

        private static void BuildGrappleSpringBay(MaterialSet mats)
        {
            var root = new GameObject("Zone3_BrassGrappleSpringBay");

            // Safe lower bridge so exploring never hits a dead-end pit.
            CreateSurfaceBox(root.transform, "GrappleLowerFloor", new Vector3(19.0f, -1.6f, 0.0f), new Vector3(8.4f, 1.0f, 4.5f), mats.DeckSteel, SurfaceType.Solid);

            // Ring A: mid-air horizontal/diagonal swing-pull anchor.
            CreateGrappleRing(root.transform, "GrappleRing_A", new Vector3(16.8f, 5.8f, 0.0f), mats);

            // D-96 Straight-Down Pull Test: upper starting deck directly above Ring B.
            CreateSurfaceBox(root.transform, "UpperDeck_D96Drop", new Vector3(20.6f, 8.6f, 0.0f), new Vector3(4.2f, 0.8f, 3.6f), mats.DeckSteel, SurfaceType.Solid);
            CreateGrappleRing(root.transform, "GrappleRing_B_StraightDownTest", new Vector3(20.6f, 3.0f, 0.0f), mats);
        }

        private static void BuildZeroGravityChamber(MaterialSet mats, out RoomEnvZone zeroGZone)
        {
            var root = new GameObject("Zone4_ZeroGravityChamber");

            // Floor, ceiling, and outer end bulkhead framing the 0.0g chamber.
            CreateSurfaceBox(root.transform, "ZeroG_Floor", new Vector3(29.5f, -0.6f, 0.0f), new Vector3(13.0f, 1.2f, 4.8f), mats.DeckSteel, SurfaceType.Solid);
            CreateSurfaceBox(root.transform, "ZeroG_Ceiling", new Vector3(29.5f, 11.2f, 0.0f), new Vector3(13.0f, 1.0f, 4.8f), mats.DeckSteel, SurfaceType.Solid);
            CreateSurfaceBox(root.transform, "ZeroG_EndWall", new Vector3(36.0f, 5.3f, 0.0f), new Vector3(1.0f, 12.0f, 4.8f), mats.DeckSteel, SurfaceType.Solid);

            // Visual glass frame & cyan indicator strips.
            CreateBox(root.transform, "ZeroG_GlassBackdrop", new Vector3(29.5f, 5.3f, 2.2f), new Vector3(12.2f, 10.6f, 0.15f), mats.ZeroGGlass, withCollider: false);
            CreateBox(root.transform, "ZeroG_LampTop", new Vector3(29.5f, 10.55f, 1.9f), new Vector3(10.5f, 0.22f, 0.22f), mats.CyanLamp, withCollider: false);
            CreateBox(root.transform, "ZeroG_LampBottom", new Vector3(29.5f, 0.15f, 1.9f), new Vector3(10.5f, 0.22f, 0.22f), mats.CyanLamp, withCollider: false);

            var zoneGo = new GameObject("RoomEnvZone_ZeroG");
            zoneGo.transform.SetParent(root.transform, false);
            zoneGo.transform.position = new Vector3(29.5f, 5.3f, 0.0f);
            var box = zoneGo.AddComponent<BoxCollider>();
            box.isTrigger = true;
            box.size = new Vector3(12.2f, 10.6f, 4.0f);

            zeroGZone = zoneGo.AddComponent<RoomEnvZone>();
            zeroGZone.Configure("Zero-G Chamber (D-79/D-92b)", 53, 0.0f, false, Vector2.zero, powered: true);
        }

        private static EevoController BuildEevoPlayer(MaterialSet mats, Vector3 spawnPos)
        {
            var playerGo = new GameObject("EEVO-03");
            playerGo.transform.position = spawnPos;

            var capsule = playerGo.AddComponent<CapsuleCollider>();
            capsule.height = 1.0f;
            capsule.radius = 0.34f;
            capsule.center = Vector3.zero;

            var bodyRoot = new GameObject("BodyRoot").transform;
            bodyRoot.SetParent(playerGo.transform, false);

            // Porcelain bell head (D-53: stays upright atop iron ball).
            var bellHead = new GameObject("BellHead").transform;
            bellHead.SetParent(bodyRoot, false);
            bellHead.localPosition = new Vector3(0.0f, 0.16f, 0.0f);

            var dome = GameObject.CreatePrimitive(PrimitiveType.Sphere);
            dome.name = "PorcelainDome";
            dome.transform.SetParent(bellHead, false);
            dome.transform.localScale = new Vector3(0.72f, 0.62f, 0.68f);
            StripCollider(dome);
            AssignMaterial(dome, mats.Porcelain);

            var skirt = GameObject.CreatePrimitive(PrimitiveType.Cylinder);
            skirt.name = "PorcelainSkirt";
            skirt.transform.SetParent(bellHead, false);
            skirt.transform.localPosition = new Vector3(0.0f, -0.14f, 0.0f);
            skirt.transform.localScale = new Vector3(0.76f, 0.16f, 0.72f);
            StripCollider(skirt);
            AssignMaterial(skirt, mats.Porcelain);

            // Obsidian-gold pendulum eye inside bell.
            var pendulumEye = GameObject.CreatePrimitive(PrimitiveType.Sphere);
            pendulumEye.name = "PendulumEye";
            pendulumEye.transform.SetParent(bellHead, false);
            pendulumEye.transform.localPosition = new Vector3(0.18f, -0.02f, -0.26f);
            pendulumEye.transform.localScale = new Vector3(0.24f, 0.24f, 0.20f);
            StripCollider(pendulumEye);
            AssignMaterial(pendulumEye, mats.ObsidianGold);

            // Iron ball visual (D-59: disabled by default; shown ONLY when holding B/F).
            var ironBall = GameObject.CreatePrimitive(PrimitiveType.Sphere);
            ironBall.name = "IronBallVisual";
            ironBall.transform.SetParent(bodyRoot, false);
            ironBall.transform.localPosition = new Vector3(0.0f, -0.12f, 0.0f);
            ironBall.transform.localScale = Vector3.one * 0.78f;
            StripCollider(ironBall);
            AssignMaterial(ironBall, mats.IronBall);
            ironBall.SetActive(false);

            // Parry glow halo.
            var parryGlow = GameObject.CreatePrimitive(PrimitiveType.Sphere);
            parryGlow.name = "ParryGlowVisual";
            parryGlow.transform.SetParent(bodyRoot, false);
            parryGlow.transform.localScale = Vector3.one * 1.45f;
            StripCollider(parryGlow);
            AssignMaterial(parryGlow, mats.ParryGlow);
            parryGlow.SetActive(false);

            // Umbrella glide wings (spread downward on A/Space glide or 0.0g air brake).
            var wings = GameObject.CreatePrimitive(PrimitiveType.Cylinder);
            wings.name = "UmbrellaWingsVisual";
            wings.transform.SetParent(bodyRoot, false);
            wings.transform.localPosition = new Vector3(0.0f, 0.24f, 0.0f);
            wings.transform.localScale = new Vector3(1.55f, 0.06f, 1.35f);
            StripCollider(wings);
            AssignMaterial(wings, mats.Porcelain);
            wings.SetActive(false);

            // Ankle copper rings (引音铜环).
            var ankles = GameObject.CreatePrimitive(PrimitiveType.Cylinder);
            ankles.name = "AnkleRingsVisual";
            ankles.transform.SetParent(bodyRoot, false);
            ankles.transform.localPosition = new Vector3(0.0f, -0.34f, 0.0f);
            ankles.transform.localScale = new Vector3(0.36f, 0.06f, 0.36f);
            StripCollider(ankles);
            AssignMaterial(ankles, mats.CopperRing);

            // Cinnabar red scarf (旧祈带) line renderer.
            var scarfGo = new GameObject("ScarfLine");
            scarfGo.transform.SetParent(playerGo.transform, false);
            var scarfLine = scarfGo.AddComponent<LineRenderer>();
            scarfLine.material = mats.ScarfCinnabar;
            scarfLine.startWidth = 0.16f;
            scarfLine.endWidth = 0.06f;
            scarfLine.shadowCastingMode = ShadowCastingMode.Off;
            scarfLine.receiveShadows = false;
            scarfLine.useWorldSpace = true;

            // D-60 Swallow real-time aim arrow.
            var arrowGo = new GameObject("SwallowArrowLine");
            arrowGo.transform.SetParent(playerGo.transform, false);
            var arrowLine = arrowGo.AddComponent<LineRenderer>();
            arrowLine.material = mats.ParryGlow;
            arrowLine.startWidth = 0.18f;
            arrowLine.endWidth = 0.04f;
            arrowLine.useWorldSpace = true;
            arrowLine.enabled = false;

            var controller = playerGo.AddComponent<EevoController>();
            controller.SetSpawnPosition(spawnPos);
            controller.WireVisualRig(
                bodyRoot,
                bellHead,
                pendulumEye.transform,
                ironBall,
                parryGlow,
                wings,
                ankles,
                scarfLine,
                arrowLine);

            return controller;
        }

        private static void BuildCameraRig(EevoController player)
        {
            var camGo = new GameObject("Main Camera");
            camGo.tag = "MainCamera";
            camGo.transform.position = new Vector3(-12.0f, 3.5f, -21.0f);

            var cam = camGo.AddComponent<Camera>();
            cam.fieldOfView = 42.0f;
            cam.nearClipPlane = 0.3f;
            cam.farClipPlane = 140.0f;
            cam.clearFlags = CameraClearFlags.SolidColor;
            cam.backgroundColor = new Color(0.04f, 0.08f, 0.12f, 1.0f);

            var urpData = camGo.AddComponent<UniversalAdditionalCameraData>();
            urpData.renderPostProcessing = true;
            urpData.antialiasing = AntialiasingMode.FastApproximateAntialiasing;

            var rig = camGo.AddComponent<CameraGravityRig>();
            rig.SetTarget(player);
        }

        private static void CreateGrappleRing(Transform parent, string name, Vector3 position, MaterialSet mats)
        {
            var ringGo = new GameObject(name);
            ringGo.transform.SetParent(parent, false);
            ringGo.transform.position = position;

            BuildArcRing(ringGo.transform, "BrassRingMesh", Vector3.zero, 0.58f, 0.16f, 12, mats.BrassAnchor);

            var reticle = GameObject.CreatePrimitive(PrimitiveType.Sphere);
            reticle.name = "TargetReticle";
            reticle.transform.SetParent(ringGo.transform, false);
            reticle.transform.localScale = Vector3.one * 0.42f;
            StripCollider(reticle);
            AssignMaterial(reticle, mats.ParryGlow);

            var anchor = ringGo.AddComponent<GrappleAnchorRing>();
            anchor.SetReticle(reticle);
        }

        private static void BuildArcRing(Transform parent, string name, Vector3 center, float radius, float thickness, int segments, Material mat)
        {
            var root = new GameObject(name);
            root.transform.SetParent(parent, false);
            root.transform.localPosition = center;

            float segLen = (2.0f * Mathf.PI * radius / segments) * 1.08f;
            for (int i = 0; i < segments; i++)
            {
                float angleRad = (i / (float)segments) * Mathf.PI * 2.0f;
                Vector3 localPos = new Vector3(Mathf.Cos(angleRad) * radius, Mathf.Sin(angleRad) * radius, 0.0f);
                var seg = CreateBox(root.transform, $"Seg_{i}", localPos, new Vector3(thickness, segLen, thickness), mat, withCollider: false);
                seg.transform.localRotation = Quaternion.Euler(0.0f, 0.0f, angleRad * Mathf.Rad2Deg);
            }
        }

        private static GameObject CreateSurfaceBox(
            Transform parent,
            string name,
            Vector3 pos,
            Vector3 scale,
            Material mat,
            SurfaceType surfaceType,
            float bounceSpeed = 16.5f)
        {
            GameObject go = CreateBox(parent, name, pos, scale, mat, withCollider: true);
            var ws = go.AddComponent<WorldSurface>();
            ws.Configure(surfaceType, bounceSpeed);
            return go;
        }

        private static GameObject CreateBox(Transform parent, string name, Vector3 pos, Vector3 scale, Material mat, bool withCollider)
        {
            var go = GameObject.CreatePrimitive(PrimitiveType.Cube);
            go.name = name;
            go.transform.SetParent(parent, false);
            go.transform.localPosition = pos;
            go.transform.localScale = scale;
            if (!withCollider) StripCollider(go);
            AssignMaterial(go, mat);
            return go;
        }

        private static void CreatePointLight(string name, Vector3 pos, Color color, float intensity, float range)
        {
            var go = new GameObject(name);
            go.transform.position = pos;
            var light = go.AddComponent<Light>();
            light.type = LightType.Point;
            light.color = color;
            light.intensity = intensity;
            light.range = range;
            light.shadows = LightShadows.None;
        }

        private static void AssignMaterial(GameObject go, Material mat)
        {
            var r = go.GetComponent<Renderer>();
            if (r != null && mat != null) r.sharedMaterial = mat;
        }

        private static void StripCollider(GameObject go)
        {
            var col = go.GetComponent<Collider>();
            if (col != null) Object.DestroyImmediate(col);
        }

        private static void EnsureFolder(string parent, string child)
        {
            string combined = $"{parent}/{child}";
            if (!AssetDatabase.IsValidFolder(combined))
            {
                AssetDatabase.CreateFolder(parent, child);
            }
        }

        private static void RegisterSceneInBuildSettings(string scenePath)
        {
            EditorBuildSettings.scenes = new[]
            {
                new EditorBuildSettingsScene(scenePath, true)
            };
        }
    }
}
