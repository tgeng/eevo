using UnityEngine;

namespace Eevo.Gameplay
{
    /// <summary>
    /// Smooth 2.5D side-scrolling camera that aligns screen-down with active gravity (D-18)
    /// while preserving free camera orientation inside 0.0g chambers.
    /// </summary>
    public sealed class CameraGravityRig : MonoBehaviour
    {
        [SerializeField] private EevoController _target;
        [SerializeField] private float _zoomDistance = 21.0f;
        [SerializeField] private Vector2 _followOffset = new Vector2(1.6f, 2.2f);
        [SerializeField] private float _followSmoothTime = 0.14f;
        [SerializeField] private float _rollAlignSpeed = 5.5f;

        private Vector3 _followVelocity;
        private float _currentRollDeg;

        public void SetTarget(EevoController target) => _target = target;

        private void LateUpdate()
        {
            if (_target == null) return;

            float dt = Mathf.Clamp(Time.unscaledDeltaTime, 0.0f, 0.05f);
            Vector3 up = _target.WorldGravityUp;
            bool hasGravity = !_target.CurrentEnv.IsZeroG;

            // D-18: Only align roll when gravity is active; keep orientation free in 0.0g.
            if (hasGravity)
            {
                float targetRollDeg = Mathf.Atan2(-up.x, up.y) * Mathf.Rad2Deg;
                _currentRollDeg = Mathf.LerpAngle(_currentRollDeg, targetRollDeg, 1.0f - Mathf.Exp(-_rollAlignSpeed * dt));
            }

            Quaternion camRot = Quaternion.Euler(0.0f, 0.0f, _currentRollDeg);
            Vector3 offsetWorld = camRot * new Vector3(_followOffset.x * _target.FacingSign, _followOffset.y, 0.0f);
            Vector3 targetPos = _target.transform.position + offsetWorld;
            targetPos.z = -_zoomDistance;

            transform.position = Vector3.SmoothDamp(transform.position, targetPos, ref _followVelocity, _followSmoothTime, Mathf.Infinity, dt);
            transform.rotation = camRot;
        }
    }
}
