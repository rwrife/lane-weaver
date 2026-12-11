using UnityEngine;
using UnityEngine.InputSystem;
using UnityEngine.InputSystem.Controls;

namespace Weaver.Input
{
    public sealed class PlayerInputReader : MonoBehaviour
    {
        private bool _touchHeld;
        private bool _touchMoved;
        private Vector2 _touchStart;
        private int _queuedLaneChange;
        private Key _leftKey = Key.A;
        private Key _rightKey = Key.D;
        private int _capturingBinding;
        private bool _tiltEnabled;
        private int _lastTiltDirection;

        public string LanePrompt
        {
            get
            {
                if (_capturingBinding != 0) return "Press a key to assign the lane control";
                if (_tiltEnabled) return "Tilt or tap the arrows to change lanes";
                if (Touchscreen.current != null) return "Swipe or tap the arrows to change lanes";
                if (Gamepad.current != null) return "D-pad to change lanes";
                return _leftKey + " / " + _rightKey + " or arrow keys to change lanes";
            }
        }

        public Key LeftKey => _leftKey;
        public Key RightKey => _rightKey;
        public bool IsCapturingBinding => _capturingBinding != 0;

        public void Configure(Key leftKey, Key rightKey, bool tiltEnabled)
        {
            if (leftKey != Key.None) _leftKey = leftKey;
            if (rightKey != Key.None) _rightKey = rightKey;
            SetTiltEnabled(tiltEnabled);
        }

        public void BeginBindingCapture(bool captureLeft)
        {
            _capturingBinding = captureLeft ? -1 : 1;
        }

        public void QueueLaneChange(int direction)
        {
            _queuedLaneChange = Mathf.Clamp(_queuedLaneChange + direction, -1, 1);
        }

        public int ReadLaneChange()
        {
            if (_capturingBinding != 0)
            {
                CaptureKeyboardBinding();
                return 0;
            }

            int direction = _queuedLaneChange;
            _queuedLaneChange = 0;

            if (Keyboard.current != null)
            {
                if (Keyboard.current[_leftKey].wasPressedThisFrame) direction = -1;
                if (Keyboard.current[_rightKey].wasPressedThisFrame) direction = 1;
                if (Keyboard.current.leftArrowKey.wasPressedThisFrame)
                    direction = -1;
                if (Keyboard.current.rightArrowKey.wasPressedThisFrame)
                    direction = 1;
            }

            if (Gamepad.current != null)
            {
                if (Gamepad.current.dpad.left.wasPressedThisFrame) direction = -1;
                if (Gamepad.current.dpad.right.wasPressedThisFrame) direction = 1;
            }

            ReadTouch(ref direction);
            ReadTilt(ref direction);
            return direction;
        }

        private void CaptureKeyboardBinding()
        {
            if (Keyboard.current == null) return;

            KeyControl[] keys = Keyboard.current.allKeys;
            for (int i = 0; i < keys.Length; i++)
            {
                KeyControl key = keys[i];
                if (!key.wasPressedThisFrame || key.keyCode == Key.Escape || key.keyCode == Key.None) continue;
                if (_capturingBinding < 0 && key.keyCode == _rightKey
                    || _capturingBinding > 0 && key.keyCode == _leftKey) continue;

                if (_capturingBinding < 0) _leftKey = key.keyCode;
                else _rightKey = key.keyCode;
                _capturingBinding = 0;
                return;
            }
        }

        private void SetTiltEnabled(bool enabled)
        {
            _tiltEnabled = enabled && Accelerometer.current != null;
            _lastTiltDirection = 0;
            if (Accelerometer.current == null) return;

            if (_tiltEnabled) InputSystem.EnableDevice(Accelerometer.current);
            else if (Accelerometer.current.enabled) InputSystem.DisableDevice(Accelerometer.current);
        }

        private void ReadTilt(ref int direction)
        {
            if (!_tiltEnabled || Accelerometer.current == null) return;

            float tilt = Accelerometer.current.acceleration.ReadValue().x;
            int tiltDirection = tilt < -0.3f ? -1 : tilt > 0.3f ? 1 : 0;
            if (tiltDirection != 0 && tiltDirection != _lastTiltDirection) direction = tiltDirection;
            _lastTiltDirection = tiltDirection;
        }

        public bool PausePressed()
        {
            return Keyboard.current != null && Keyboard.current.escapeKey.wasPressedThisFrame
                || Gamepad.current != null && Gamepad.current.startButton.wasPressedThisFrame;
        }

        public bool RestartPressed()
        {
            return Keyboard.current != null && (Keyboard.current.enterKey.wasPressedThisFrame || Keyboard.current.spaceKey.wasPressedThisFrame)
                || Gamepad.current != null && Gamepad.current.buttonSouth.wasPressedThisFrame;
        }

        private void ReadTouch(ref int direction)
        {
            if (Touchscreen.current == null) return;

            var touch = Touchscreen.current.primaryTouch;
            if (touch.press.wasPressedThisFrame)
            {
                _touchHeld = true;
                _touchMoved = false;
                _touchStart = touch.position.ReadValue();
            }

            if (_touchHeld && touch.press.isPressed && !_touchMoved)
            {
                float delta = touch.position.ReadValue().x - _touchStart.x;
                if (Mathf.Abs(delta) >= 55f)
                {
                    direction = delta < 0 ? -1 : 1;
                    _touchMoved = true;
                }
            }

            if (touch.press.wasReleasedThisFrame) _touchHeld = false;
        }
    }
}
