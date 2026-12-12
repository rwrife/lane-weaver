using UnityEngine.InputSystem;

namespace Weaver.Input
{
    public static class InputPromptProvider
    {
        public static string LaneChangePrompt(bool tiltEnabled, Key leftKey, Key rightKey)
        {
            if (tiltEnabled && Accelerometer.current != null) return "Tilt or tap the arrows to change lanes";
            if (Touchscreen.current != null) return "Swipe or tap the arrows to change lanes";
            if (Gamepad.current != null) return "D-pad to change lanes";
            return leftKey + " / " + rightKey + " or arrow keys to change lanes";
        }
    }
}
