using System.Numerics;

namespace Eevo.Core
{
    /// <summary>
    /// Under-damped harmonic spring grapple tether (D-96).
    /// Pulls strictly toward the anchor center with zero artificial upward pop-up
    /// and never auto-detaches while held, so pulling straight down from above oscillates cleanly to rest.
    /// </summary>
    public static class GrappleSpring
    {
        /// <summary>
        /// Advances one semi-implicit Euler spring integration step.
        /// </summary>
        public static Vector2 Step(
            Vector2 pos,
            Vector2 vel,
            Vector2 anchorPos,
            float dt,
            out Vector2 nextVel,
            float stiffness = EevoConfig.GrappleSpringStiffness,
            float damping = EevoConfig.GrappleSpringDamping,
            float maxAccel = EevoConfig.GrappleMaxAccel,
            float maxSpeed = EevoConfig.GrappleMaxSpeed)
        {
            if (dt <= 0.0f)
            {
                nextVel = vel;
                return pos;
            }

            Vector2 toAnchor = anchorPos - pos;
            Vector2 rawAccel = (toAnchor * stiffness) - (vel * damping);
            Vector2 clampedAccel = EevoCoreMath.ClampLength(rawAccel, maxAccel);

            nextVel = EevoCoreMath.ClampLength(vel + clampedAccel * dt, maxSpeed);
            return pos + nextVel * dt;
        }

        /// <summary>
        /// Computes release velocity on detach: releasing RT preserves momentum,
        /// whereas pressing Jump (A/Space) applies an intentional upward launch.
        /// </summary>
        public static Vector2 ComputeReleaseVelocity(
            Vector2 currentVel,
            bool jumpPressed,
            float jumpPopSpeed = EevoConfig.GrappleJumpPopSpeed)
        {
            if (!jumpPressed) return currentVel;
            float nextY = currentVel.Y > jumpPopSpeed ? currentVel.Y : jumpPopSpeed;
            return new Vector2(currentVel.X, nextY);
        }
    }
}
