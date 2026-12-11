using UnityEngine;
using UnityEngine.InputSystem;

namespace Weaver.Input
{
    public sealed class PlayerInputReader : MonoBehaviour
    {
        private bool _touchHeld;
        private bool _touchMoved;
        private Vector2 _touchStart;
        private int _queuedLaneChange;

        public string LanePrompt
        {
            get
            {
                if (Touchscreen.current != null) return "Swipe or tap the arrows to change lanes";
                if (Gamepad.current != null) return "D-pad to change lanes";
                return "A / D or arrow keys to change lanes";
            }
        }

        public void QueueLaneChange(int direction)
        {
            _queuedLaneChange = Mathf.Clamp(_queuedLaneChange + direction, -1, 1);
        }

        public int ReadLaneChange()
        {
            int direction = _queuedLaneChange;
            _queuedLaneChange = 0;

            if (Keyboard.current != null)
            {
                if (Keyboard.current.leftArrowKey.wasPressedThisFrame || Keyboard.current.aKey.wasPressedThisFrame)
                    direction = -1;
                if (Keyboard.current.rightArrowKey.wasPressedThisFrame || Keyboard.current.dKey.wasPressedThisFrame)
                    direction = 1;
            }

            if (Gamepad.current != null)
            {
                if (Gamepad.current.dpad.left.wasPressedThisFrame) direction = -1;
                if (Gamepad.current.dpad.right.wasPressedThisFrame) direction = 1;
            }

            ReadTouch(ref direction);
            return direction;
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
