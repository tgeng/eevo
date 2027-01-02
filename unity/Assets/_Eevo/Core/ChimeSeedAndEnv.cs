using System;
using System.Collections.Generic;
using System.Numerics;

namespace Eevo.Core
{
    /// <summary>
    /// Deterministic Chime-000 ~ Chime-999 seed generator (D-50) using SplitMix32 so ship layouts
    /// remain identical across machines and runs without relying on UnityEngine.Random.
    /// </summary>
    public readonly struct ChimeSeed
    {
        public const int SeedCount = 1000;
        public readonly int Index;

        public string ShipId => $"Chime-{Index:000}";

        public ChimeSeed(int seed)
        {
            Index = NormalizeIndex(seed);
        }

        public static int NormalizeIndex(int seed)
        {
            int mod = seed % SeedCount;
            return mod < 0 ? mod + SeedCount : mod;
        }

        public static string FormatId(int seed) => $"Chime-{NormalizeIndex(seed):000}";

        /// <summary>Creates a fresh deterministic PRNG seeded strictly from this ship number.</summary>
        public DeterministicRng CreateRng() => new DeterministicRng((uint)Index * 2654435761u + 0x9E3779B9u);

        /// <summary>
        /// Picks deterministic damaged aging cabins while respecting protected landmark indices (D-98).
        /// </summary>
        public int[] PickDamagedCabinIndices(int totalCabins, int damageCount, IReadOnlyCollection<int> protectedWhitelist)
        {
            if (totalCabins <= 0 || damageCount <= 0) return Array.Empty<int>();

            var candidates = new List<int>(totalCabins);
            for (int i = 0; i < totalCabins; i++)
            {
                if (protectedWhitelist == null || !Contains(protectedWhitelist, i))
                {
                    candidates.Add(i);
                }
            }

            int pickCount = Math.Min(damageCount, candidates.Count);
            if (pickCount <= 0) return Array.Empty<int>();

            var rng = CreateRng();
            // Fisher-Yates prefix shuffle keeps selection O(pickCount) with zero retry loops.
            for (int i = 0; i < pickCount; i++)
            {
                int swapIdx = i + rng.NextInt(candidates.Count - i);
                int tmp = candidates[i];
                candidates[i] = candidates[swapIdx];
                candidates[swapIdx] = tmp;
            }

            int[] result = new int[pickCount];
            for (int i = 0; i < pickCount; i++)
            {
                result[i] = candidates[i];
            }
            return result;
        }

        private static bool Contains(IReadOnlyCollection<int> items, int value)
        {
            foreach (int item in items)
            {
                if (item == value) return true;
            }
            return false;
        }
    }

    /// <summary>
    /// Minimal portable SplitMix32 PRNG kept in Core for repeatable Seed generation.
    /// </summary>
    public struct DeterministicRng
    {
        private uint _state;

        public DeterministicRng(uint seed)
        {
            _state = seed;
        }

        public uint NextUInt()
        {
            _state += 0x9E3779B9u;
            uint z = _state;
            z = (z ^ (z >> 16)) * 0x85EBCA6Bu;
            z = (z ^ (z >> 13)) * 0xC2B2AE35u;
            return z ^ (z >> 16);
        }

        public int NextInt(int exclusiveMax)
        {
            if (exclusiveMax <= 1) return 0;
            return (int)(NextUInt() % (uint)exclusiveMax);
        }

        public float NextFloat01() => (NextUInt() >> 8) * (1.0f / 16777216.0f);
    }

    /// <summary>
    /// Minimal 4-parameter room environment descriptor (D-85) replacing per-room special-case scripts.
    /// </summary>
    public readonly struct RoomEnv : IEquatable<RoomEnv>
    {
        public readonly float GravityG;
        public readonly bool InVacuum;
        public readonly Vector2 WindVec;
        public readonly bool Powered;

        public bool IsZeroG => MathF.Abs(GravityG) <= 0.001f;

        /// <summary>D-85: Outage lighting never drops below 25% so silhouettes remain legible.</summary>
        public float AmbientBrightnessFactor => Powered ? 1.0f : EevoConfig.MinPowerOutageAmbientFactor;

        public RoomEnv(float gravityG, bool inVacuum, Vector2 windVec, bool powered = true)
        {
            GravityG = gravityG < 0.0f ? 0.0f : gravityG;
            InVacuum = inVacuum;
            WindVec = windVec;
            Powered = powered;
        }

        public static RoomEnv StandardGravity(float gravityG = 1.0f, bool powered = true) =>
            new RoomEnv(gravityG, false, Vector2.Zero, powered);

        public static RoomEnv ZeroGAir(bool powered = true) =>
            new RoomEnv(0.0f, false, Vector2.Zero, powered);

        public static RoomEnv ZeroGVacuum(bool powered = true) =>
            new RoomEnv(0.0f, true, Vector2.Zero, powered);

        public RoomEnv WithGravity(float gravityG) => new RoomEnv(gravityG, InVacuum, WindVec, Powered);
        public RoomEnv WithVacuum(bool inVacuum) => new RoomEnv(GravityG, inVacuum, WindVec, Powered);
        public RoomEnv WithPower(bool powered) => new RoomEnv(GravityG, InVacuum, WindVec, powered);

        public bool Equals(RoomEnv other) =>
            MathF.Abs(GravityG - other.GravityG) < 1e-4f &&
            InVacuum == other.InVacuum &&
            (WindVec - other.WindVec).LengthSquared() < 1e-6f &&
            Powered == other.Powered;

        public override bool Equals(object obj) => obj is RoomEnv other && Equals(other);

        public override int GetHashCode() => HashCode.Combine(GravityG, InVacuum, WindVec, Powered);
    }

    /// <summary>
    /// Enforces D-85 last_touched_by_player ownership so wind-blown or ambient hazards
    /// cannot deal AFK environmental cheese damage to Bosses (protecting D-68).
    /// </summary>
    public sealed class PlayerTouchOwnership
    {
        public bool LastTouchedByPlayer { get; private set; }
        public double LastTouchTime { get; private set; }

        public void MarkPlayerTouch(double timeSeconds)
        {
            LastTouchedByPlayer = true;
            LastTouchTime = timeSeconds;
        }

        public void ClearOwnership()
        {
            LastTouchedByPlayer = false;
        }

        public bool CanCreditBossDamage(bool targetVulnerable) =>
            LastTouchedByPlayer && targetVulnerable;
    }
}
