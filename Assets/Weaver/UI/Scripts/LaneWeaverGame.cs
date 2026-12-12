using System;
using System.Collections.Generic;
using System.IO;
using UnityEngine;
using UnityEngine.EventSystems;
using UnityEngine.InputSystem;
using UnityEngine.InputSystem.UI;
using UnityEngine.UI;
using Weaver.Core;
using Weaver.Input;
using Weaver.Physics;
using Weaver.Persistence;
using Weaver.Presentation;
using Weaver.Routes;

namespace Weaver.UI
{
    public sealed class LaneWeaverGame : MonoBehaviour
    {
        private const float LaneWidth = 3.2f;
        private const float SpawnZ = 75f;
        private const int VehicleCount = 18;

        private readonly TrafficVehicleController[] _vehicles = new TrafficVehicleController[VehicleCount];
        private readonly Material[] _vehicleMaterials = new Material[VehicleCount];
        private readonly GameObject[] _speedLines = new GameObject[6];
        private readonly List<Material> _ownedMaterials = new List<Material>();
        private Camera _camera;
        private MotorcycleController _motorcycle;
        private RoadSegmentPool _road;
        private ParallaxBackdrop _backdrop;
        private ProceduralAudioMixer _audioMixer;
        private PlayerInputReader _input;
        private TrafficScheduler _scheduler;
        private ScoreState _score;
        private RouteDefinition _route;
        private Material _roadMaterial;
        private Material _markingMaterial;
        private Material _floorMaterial;
        private Text _distanceLabel;
        private Text _scoreLabel;
        private Text _statusLabel;
        private Text _promptLabel;
        private Text _settingsStateLabel;
        private Text _settingsTitleLabel;
        private Text _panelRecordsLabel;
        private Text _recordsLabel;
        private Button _pauseButton;
        private Button _restartButton;
        private Button _optionsButton;
        private Button _leftButton;
        private Button _rightButton;
        private Button _routeAudioButton;
        private Button _routeCycleButton;
        private Button _muteButton;
        private Slider _musicSlider;
        private Slider _sfxSlider;
        private Text _audioRouteLabel;
        private Text _musicValueLabel;
        private Text _sfxValueLabel;
        private Text _qualityLabel;
        private GameObject _settingsPanel;
        private GameObject _audioPanel;
        private readonly List<Text> _textLabels = new List<Text>();
        private readonly List<int> _fontSizes = new List<int>();
        private readonly List<Image> _buttonImages = new List<Image>();
        private SettingsStore _settingsStore;
        private PlayerSettingsData _settings;
        private RecordBookStore _recordBookStore;
        private RecordBookData _recordBook;
        private RecordFilePickerReceiver _filePickerReceiver;
        private CanvasScaler _canvasScaler;
        private bool _recordBookCorrupt;
        private bool _confirmReset;
        private float _elapsed;
        private float _distance;
        private float _spawnTimer;
        private float _shakeTime;
        private Vector3 _cameraBasePosition;
        private bool _started;
        private bool _gameOver;
        private bool _paused;
        private int _lastDistanceHud = -1;
        private int _lastScoreHud = -1;
        private int _lastMultiplierHud = -1;

        public bool IsRunning => _started && !_paused && !_gameOver;
        public bool IsGameOver => _gameOver;
        public float Distance => _distance;

        private void Start()
        {
            Application.targetFrameRate = 60;
            Screen.sleepTimeout = SleepTimeout.NeverSleep;
            _settingsStore = new SettingsStore();
            _settings = _settingsStore.Load();
            LoadRecordBook();
            _route = RouteDefinition.Create(_settings.route);
            _roadMaterial = MakeMaterial(_route.roadColor);
            _markingMaterial = MakeMaterial(_route.markingColor);
            BuildWorld();
            BuildInterface();
            ApplyRouteQuality();
            ApplyAccessibilitySettings();
            ShowStartScreen();
        }

        private void Update()
        {
            if (!_started)
            {
                UpdateSpeedEffects(0f);
                if (ProcessBindingCapture()) return;
                if (_input.RestartPressed()) StartRun();
                return;
            }

            if (_gameOver)
            {
                UpdateSpeedEffects(0f);
                if (_input.RestartPressed()) StartRun();
                return;
            }

            SetTouchControlsVisible(Touchscreen.current != null);
            if (_input.PausePressed()) TogglePause();
            if (_paused)
            {
                _audioMixer.SetEngineSpeed(0f, false);
                UpdateSpeedEffects(0f);
                ProcessBindingCapture();
                return;
            }

            int shift = _input.ReadLaneChange();
            if (shift != 0)
            {
                _motorcycle.Shift(shift);
                _audioMixer.PlayLaneChange();
            }

            float deltaTime = Time.deltaTime;
            _elapsed += deltaTime;
            float speed = RoadMath.Speed(_elapsed, 18f, 0.35f, 42f);
            float travel = speed * deltaTime;
            _audioMixer.SetEngineSpeed(speed, true);
            _distance += travel;
            _motorcycle.Tick(deltaTime, LaneWidth);
            _road.Tick(travel);
            _backdrop.Tick(travel, _settings.reducedMotion);
            TickTraffic(travel);

            _spawnTimer -= deltaTime;
            if (_spawnTimer <= 0f)
            {
                int? lane = _scheduler.Next(_elapsed);
                if (lane.HasValue) SpawnTraffic(lane.Value);
                _spawnTimer = Mathf.Max(0.35f, 1.05f - _elapsed * 0.003f);
            }

            UpdateHud();
            UpdateSpeedEffects(speed);
        }

        private void BuildWorld()
        {
            _camera = new GameObject("Road camera").AddComponent<Camera>();
            _camera.transform.position = new Vector3(0f, 21f, -22f);
            _cameraBasePosition = _camera.transform.position;
            _camera.transform.rotation = Quaternion.Euler(35f, 0f, 0f);
            _camera.fieldOfView = 58f;
            _camera.farClipPlane = 180f;
            _camera.backgroundColor = _route.skyColor;
            _camera.clearFlags = CameraClearFlags.SolidColor;
            _camera.allowHDR = false;
            _camera.gameObject.AddComponent<AudioListener>();

            _floorMaterial = MakeMaterial(_route.sceneryColor);
            GameObject floor = CreatePrimitive("Route floor", PrimitiveType.Plane,
                new Vector3(0f, -0.5f, 45f), new Vector3(40f, 1f, 180f), _floorMaterial);
            RemoveCollider(floor);

            _backdrop = new GameObject("Parallax backdrop").AddComponent<ParallaxBackdrop>();
            _backdrop.transform.position = new Vector3(0f, 0f, -8f);
            _backdrop.Initialize(_route.sceneryColor, _route.markingColor, _route.skyColor);

            _audioMixer = gameObject.AddComponent<ProceduralAudioMixer>();
            _audioMixer.Configure(_settings.musicVolume, _settings.sfxVolume, _settings.muteAll,
                _route.ambientToneHz, _route.ambientNoise);

            _road = new GameObject("Road segment pool").AddComponent<RoadSegmentPool>();
            _road.Initialize(_roadMaterial, _markingMaterial);
            _road.transform.position = new Vector3(0f, 0f, -8f);

            for (int i = 0; i < _vehicles.Length; i++)
            {
                _vehicleMaterials[i] = MakeMaterial(_route.trafficColors[i % _route.trafficColors.Length]);
                GameObject vehicle = CreatePrimitive("Pooled traffic " + i, PrimitiveType.Cube,
                    Vector3.zero, new Vector3(1.7f, 1.3f, 3.4f), _vehicleMaterials[i]);
                vehicle.transform.SetParent(transform, true);
                _vehicles[i] = vehicle.AddComponent<TrafficVehicleController>();
                vehicle.SetActive(false);
            }

            GameObject motorcycle = new GameObject("Motorcycle");
            motorcycle.transform.position = new Vector3(0f, 0.8f, 0f);
            _motorcycle = motorcycle.AddComponent<MotorcycleController>();
            _motorcycle.Initialize(3, 1);
            CreatePrimitive("Motorcycle body", PrimitiveType.Cube,
                new Vector3(0f, 0.85f, 0f), new Vector3(0.8f, 0.55f, 2.1f), MakeMaterial(new Color(0.10f, 0.82f, 0.96f)), motorcycle.transform);
            CreatePrimitive("Front fairing", PrimitiveType.Cube,
                new Vector3(0f, 1.15f, 0.65f), new Vector3(0.68f, 0.6f, 0.8f), MakeMaterial(new Color(0.15f, 0.29f, 0.42f)), motorcycle.transform);
            CreatePrimitive("Rider", PrimitiveType.Sphere,
                new Vector3(0f, 1.65f, -0.1f), new Vector3(0.55f, 0.7f, 0.55f), MakeMaterial(new Color(0.95f, 0.76f, 0.48f)), motorcycle.transform);
            CreatePrimitive("Front wheel", PrimitiveType.Cylinder,
                new Vector3(0f, 0.35f, 0.78f), new Vector3(0.43f, 0.16f, 0.43f), MakeMaterial(Color.black), motorcycle.transform).transform.localRotation = Quaternion.Euler(90f, 0f, 0f);
            CreatePrimitive("Rear wheel", PrimitiveType.Cylinder,
                new Vector3(0f, 0.35f, -0.78f), new Vector3(0.43f, 0.16f, 0.43f), MakeMaterial(Color.black), motorcycle.transform).transform.localRotation = Quaternion.Euler(90f, 0f, 0f);

            _input = new GameObject("Player input").AddComponent<PlayerInputReader>();
            _input.Configure(_settings.leftKey, _settings.rightKey, _settings.tiltSteering);
            _filePickerReceiver = gameObject.AddComponent<RecordFilePickerReceiver>();
            _filePickerReceiver.Completed = HandleRecordPickerResponse;
        }

        private void BuildInterface()
        {
            GameObject eventSystem = new GameObject("Event system", typeof(EventSystem));
            InputSystemUIInputModule inputModule = eventSystem.AddComponent<InputSystemUIInputModule>();
            inputModule.AssignDefaultActions();

            GameObject canvasObject = new GameObject("Lane Weaver UI", typeof(Canvas), typeof(CanvasScaler), typeof(GraphicRaycaster));
            Canvas canvas = canvasObject.GetComponent<Canvas>();
            canvas.renderMode = RenderMode.ScreenSpaceOverlay;
            _canvasScaler = canvasObject.GetComponent<CanvasScaler>();
            _canvasScaler.uiScaleMode = CanvasScaler.ScaleMode.ScaleWithScreenSize;
            _canvasScaler.referenceResolution = new Vector2(1920f, 1080f);
            _canvasScaler.matchWidthOrHeight = 0.5f;

            _distanceLabel = MakeText(canvas.transform, "Distance: 0 m", 42, TextAnchor.UpperLeft,
                new Vector2(0f, 1f), new Vector2(0f, 1f), new Vector2(40f, -40f), new Vector2(520f, 70f));
            _scoreLabel = MakeText(canvas.transform, "Clean passes: 0", 34, TextAnchor.UpperLeft,
                new Vector2(0f, 1f), new Vector2(0f, 1f), new Vector2(40f, -112f), new Vector2(520f, 64f));
            _promptLabel = MakeText(canvas.transform, _input.LanePrompt, 26, TextAnchor.LowerCenter,
                new Vector2(0.5f, 0f), new Vector2(0.5f, 0f), new Vector2(0f, 28f), new Vector2(900f, 54f));
            _statusLabel = MakeText(canvas.transform, "", 52, TextAnchor.MiddleCenter,
                new Vector2(0.5f, 0.58f), new Vector2(0.5f, 0.58f), Vector2.zero, new Vector2(1100f, 180f));
            _recordsLabel = MakeText(canvas.transform, "", 27, TextAnchor.MiddleCenter,
                new Vector2(0.5f, 0.4f), new Vector2(0.5f, 0.4f), Vector2.zero, new Vector2(1100f, 140f));

            _pauseButton = MakeButton(canvas.transform, "PAUSE", new Vector2(1f, 1f), new Vector2(1f, 1f),
                new Vector2(-110f, -65f), new Vector2(160f, 72f), TogglePause);
            _restartButton = MakeButton(canvas.transform, "RIDE AGAIN", new Vector2(0.5f, 0.37f), new Vector2(0.5f, 0.37f),
                Vector2.zero, new Vector2(360f, 88f), StartRun);
            _optionsButton = MakeButton(canvas.transform, "OPTIONS", new Vector2(1f, 1f), new Vector2(1f, 1f),
                new Vector2(-110f, -155f), new Vector2(160f, 72f), OpenSettings);
            _leftButton = MakeButton(canvas.transform, "‹", new Vector2(0f, 0f), new Vector2(0f, 0f),
                new Vector2(130f, 145f), new Vector2(150f, 130f), () => _input.QueueLaneChange(-1));
            _rightButton = MakeButton(canvas.transform, "›", new Vector2(1f, 0f), new Vector2(1f, 0f),
                new Vector2(-130f, 145f), new Vector2(150f, 130f), () => _input.QueueLaneChange(1));
            BuildSettingsPanel(canvas.transform);
            BuildRouteAudioPanel(canvas.transform);
            BuildSpeedLines(canvas.transform);
            SetTouchControlsVisible(Touchscreen.current != null);
            _restartButton.gameObject.SetActive(false);
            _settingsPanel.SetActive(false);
            _audioPanel.SetActive(false);
        }

        private void ShowStartScreen()
        {
            _started = false;
            _statusLabel.text = "LANE WEAVER\n" + _route.routeName.ToUpperInvariant();
            UpdateRecordsSummary();
            _restartButton.GetComponentInChildren<Text>().text = "START RIDE";
            _restartButton.gameObject.SetActive(true);
            _pauseButton.gameObject.SetActive(false);
            _optionsButton.gameObject.SetActive(true);
            if (EventSystem.current != null) EventSystem.current.SetSelectedGameObject(_restartButton.gameObject);
        }

        public void StartRun()
        {
            _elapsed = 0f;
            _distance = 0f;
            _spawnTimer = 0.6f;
            _scheduler = new TrafficScheduler((uint)Random.Range(1, int.MaxValue), 3, _route.routeId);
            _score = new ScoreState();
            _gameOver = false;
            _paused = false;
            _started = true;
            _settingsPanel.SetActive(false);
            _audioPanel.SetActive(false);
            _optionsButton.gameObject.SetActive(false);
            _motorcycle.ResetToCenter();
            for (int i = 0; i < _vehicles.Length; i++) _vehicles[i].Despawn();
            _statusLabel.text = "";
            _restartButton.gameObject.SetActive(false);
            _pauseButton.gameObject.SetActive(true);
            _pauseButton.GetComponentInChildren<Text>().text = "PAUSE";
            if (EventSystem.current != null) EventSystem.current.SetSelectedGameObject(null);
            UpdateHud();
        }

        private void TickTraffic(float travel)
        {
            float playerX = _motorcycle.transform.position.x;
            for (int i = 0; i < _vehicles.Length; i++)
            {
                TrafficVehicleController vehicle = _vehicles[i];
                if (!vehicle.IsActive) continue;

                float previousZ = vehicle.PreviousZ;
                vehicle.Tick(travel);
                if (!vehicle.IsActive) continue;

                Vector3 position = vehicle.transform.position;
                if (RoadMath.Overlaps(playerX, 0f, 1.2f, 2.6f, position.x, position.z, 1.7f, 3.4f))
                {
                    EndRun();
                    return;
                }

                if (previousZ > 1.7f && position.z <= 1.7f && Mathf.Abs(playerX - position.x) < LaneWidth * 1.2f)
                {
                    _score.CleanPass(100);
                    _audioMixer.PlayPassBy();
                    _shakeTime = 0.11f;
                }
            }
        }

        private void SpawnTraffic(int lane)
        {
            for (int i = 0; i < _vehicles.Length; i++)
            {
                if (!_vehicles[i].IsActive)
                {
                    _vehicles[i].Spawn(lane, LaneWidth, SpawnZ);
                    return;
                }
            }
        }

        public void EndRun()
        {
            if (!_started || _gameOver) return;
            _gameOver = true;
            _score.Collision();
            _audioMixer.SetEngineSpeed(0f, false);
            SaveCompletedRun();
            _statusLabel.text = "RUN OVER\n" + Mathf.FloorToInt(_distance).ToString("N0") + " m";
            _restartButton.GetComponentInChildren<Text>().text = "RIDE AGAIN";
            _restartButton.gameObject.SetActive(true);
            _pauseButton.gameObject.SetActive(false);
            _optionsButton.gameObject.SetActive(false);
        }

        private void TogglePause()
        {
            if (!_started || _gameOver) return;
            _paused = !_paused;
            _settingsPanel.SetActive(false);
            _audioPanel.SetActive(false);
            _optionsButton.gameObject.SetActive(_paused);
            _statusLabel.text = _paused ? "PAUSED" : "";
            _pauseButton.GetComponentInChildren<Text>().text = _paused ? "RESUME" : "PAUSE";
            Time.timeScale = _paused ? 0f : 1f;
            if (_paused && EventSystem.current != null) EventSystem.current.SetSelectedGameObject(_optionsButton.gameObject);
        }

        private void UpdateHud()
        {
            int distance = Mathf.FloorToInt(_distance);
            if (distance != _lastDistanceHud)
            {
                _distanceLabel.text = "DISTANCE  " + distance.ToString("N0") + " m";
                _lastDistanceHud = distance;
            }

            if (_score.Score != _lastScoreHud || _score.Multiplier != _lastMultiplierHud)
            {
                _scoreLabel.text = "CLEAN PASSES  " + _score.Score.ToString("N0") + "   x" + _score.Multiplier;
                _lastScoreHud = _score.Score;
                _lastMultiplierHud = _score.Multiplier;
            }

            if (_promptLabel.text != _input.LanePrompt) _promptLabel.text = _input.LanePrompt;
        }

        private void SetTouchControlsVisible(bool visible)
        {
            _leftButton.gameObject.SetActive(visible);
            _rightButton.gameObject.SetActive(visible);
        }

        private void BuildSettingsPanel(Transform parent)
        {
            _settingsPanel = new GameObject("Accessibility settings", typeof(RectTransform), typeof(Image));
            _settingsPanel.transform.SetParent(parent, false);
            RectTransform panelRect = _settingsPanel.GetComponent<RectTransform>();
            panelRect.anchorMin = new Vector2(0.5f, 0.5f);
            panelRect.anchorMax = new Vector2(0.5f, 0.5f);
            panelRect.sizeDelta = new Vector2(760f, 1120f);
            _settingsPanel.GetComponent<Image>().color = new Color(0.025f, 0.055f, 0.09f, 0.98f);

            _settingsTitleLabel = MakeText(_settingsPanel.transform, "ACCESSIBILITY & CONTROLS", 36, TextAnchor.MiddleCenter,
                new Vector2(0.5f, 1f), new Vector2(0.5f, 1f), new Vector2(0f, -58f), new Vector2(700f, 70f));
            _settingsStateLabel = MakeText(_settingsPanel.transform, "", 20, TextAnchor.MiddleCenter,
                new Vector2(0.5f, 0f), new Vector2(0.5f, 0f), new Vector2(0f, 110f), new Vector2(680f, 46f));
            _panelRecordsLabel = MakeText(_settingsPanel.transform, "", 22, TextAnchor.MiddleCenter,
                new Vector2(0.5f, 1f), new Vector2(0.5f, 1f), new Vector2(0f, -112f), new Vector2(680f, 48f));

            MakeButton(_settingsPanel.transform, "", new Vector2(0.5f, 1f), new Vector2(0.5f, 1f),
                new Vector2(0f, -180f), new Vector2(620f, 64f), ToggleReducedMotion);
            MakeButton(_settingsPanel.transform, "", new Vector2(0.5f, 1f), new Vector2(0.5f, 1f),
                new Vector2(0f, -255f), new Vector2(620f, 64f), ToggleFlashLimit);
            MakeButton(_settingsPanel.transform, "", new Vector2(0.5f, 1f), new Vector2(0.5f, 1f),
                new Vector2(0f, -330f), new Vector2(620f, 64f), ToggleHighContrast);
            MakeButton(_settingsPanel.transform, "", new Vector2(0.5f, 1f), new Vector2(0.5f, 1f),
                new Vector2(0f, -405f), new Vector2(620f, 64f), ToggleTilt);
            MakeButton(_settingsPanel.transform, "", new Vector2(0.5f, 1f), new Vector2(0.5f, 1f),
                new Vector2(0f, -480f), new Vector2(620f, 64f), CycleTextScale);
            MakeButton(_settingsPanel.transform, "", new Vector2(0.5f, 1f), new Vector2(0.5f, 1f),
                new Vector2(0f, -555f), new Vector2(300f, 64f), () => _input.BeginBindingCapture(true));
            MakeButton(_settingsPanel.transform, "", new Vector2(0.5f, 1f), new Vector2(0.5f, 1f),
                new Vector2(0f, -630f), new Vector2(300f, 64f), () => _input.BeginBindingCapture(false));
            MakeButton(_settingsPanel.transform, "EXPORT RECORDS", new Vector2(0.5f, 1f), new Vector2(0.5f, 1f),
                new Vector2(0f, -705f), new Vector2(620f, 64f), ExportRecords);
            MakeButton(_settingsPanel.transform, "RESTORE RECORDS", new Vector2(0.5f, 1f), new Vector2(0.5f, 1f),
                new Vector2(0f, -780f), new Vector2(620f, 64f), ImportRecords);
            MakeButton(_settingsPanel.transform, "", new Vector2(0.5f, 1f), new Vector2(0.5f, 1f),
                new Vector2(0f, -855f), new Vector2(620f, 64f), ResetRecords);
            _routeAudioButton = MakeButton(_settingsPanel.transform, "ROUTE & AUDIO", new Vector2(0.5f, 1f), new Vector2(0.5f, 1f),
                new Vector2(0f, -930f), new Vector2(620f, 64f), OpenRouteAudio);
            MakeButton(_settingsPanel.transform, "DONE", new Vector2(0.5f, 0f), new Vector2(0.5f, 0f),
                new Vector2(0f, 25f), new Vector2(300f, 64f), CloseSettings);
            UpdateSettingsLabels();
        }

        private void BuildRouteAudioPanel(Transform parent)
        {
            _audioPanel = new GameObject("Route and audio settings", typeof(RectTransform), typeof(Image));
            _audioPanel.transform.SetParent(parent, false);
            RectTransform panelRect = _audioPanel.GetComponent<RectTransform>();
            panelRect.anchorMin = new Vector2(0.5f, 0.5f);
            panelRect.anchorMax = new Vector2(0.5f, 0.5f);
            panelRect.sizeDelta = new Vector2(760f, 790f);
            _audioPanel.GetComponent<Image>().color = new Color(0.025f, 0.055f, 0.09f, 0.98f);

            MakeText(_audioPanel.transform, "ROUTE & AUDIO", 36, TextAnchor.MiddleCenter,
                new Vector2(0.5f, 1f), new Vector2(0.5f, 1f), new Vector2(0f, -58f), new Vector2(700f, 70f));
            _audioRouteLabel = MakeText(_audioPanel.transform, "", 24, TextAnchor.MiddleCenter,
                new Vector2(0.5f, 1f), new Vector2(0.5f, 1f), new Vector2(0f, -125f), new Vector2(700f, 52f));
            _routeCycleButton = MakeButton(_audioPanel.transform, "", new Vector2(0.5f, 1f), new Vector2(0.5f, 1f),
                new Vector2(0f, -190f), new Vector2(620f, 62f), CycleRoute);
            _musicValueLabel = MakeText(_audioPanel.transform, "", 22, TextAnchor.MiddleCenter,
                new Vector2(0.5f, 1f), new Vector2(0.5f, 1f), new Vector2(0f, -275f), new Vector2(620f, 44f));
            _musicSlider = MakeSlider(_audioPanel.transform, "Music volume", -330f, _settings.musicVolume,
                value => { _settings.musicVolume = value; _audioMixer.SetMusicVolume(value); UpdateRouteAudioLabels(); });
            _sfxValueLabel = MakeText(_audioPanel.transform, "", 22, TextAnchor.MiddleCenter,
                new Vector2(0.5f, 1f), new Vector2(0.5f, 1f), new Vector2(0f, -420f), new Vector2(620f, 44f));
            _sfxSlider = MakeSlider(_audioPanel.transform, "Effects volume", -475f, _settings.sfxVolume,
                value => { _settings.sfxVolume = value; _audioMixer.SetSfxVolume(value); UpdateRouteAudioLabels(); });
            _muteButton = MakeButton(_audioPanel.transform, "", new Vector2(0.5f, 1f), new Vector2(0.5f, 1f),
                new Vector2(0f, -555f), new Vector2(620f, 62f), ToggleMuteAll);
            _qualityLabel = MakeText(_audioPanel.transform, "", 18, TextAnchor.MiddleCenter,
                new Vector2(0.5f, 1f), new Vector2(0.5f, 1f), new Vector2(0f, -625f), new Vector2(680f, 48f));
            MakeButton(_audioPanel.transform, "BACK", new Vector2(0.5f, 0f), new Vector2(0.5f, 0f),
                new Vector2(0f, 28f), new Vector2(300f, 62f), CloseRouteAudio);
            UpdateRouteAudioLabels();
        }

        private Slider MakeSlider(Transform parent, string name, float y, float value, Action<float> changed)
        {
            GameObject root = new GameObject(name, typeof(RectTransform), typeof(Image), typeof(Slider));
            root.transform.SetParent(parent, false);
            RectTransform rootRect = root.GetComponent<RectTransform>();
            rootRect.anchorMin = rootRect.anchorMax = new Vector2(0.5f, 1f);
            rootRect.anchoredPosition = new Vector2(0f, y);
            rootRect.sizeDelta = new Vector2(560f, 40f);
            root.GetComponent<Image>().color = new Color(0.12f, 0.17f, 0.23f);

            GameObject fillArea = new GameObject("Fill area", typeof(RectTransform));
            fillArea.transform.SetParent(root.transform, false);
            RectTransform fillAreaRect = fillArea.GetComponent<RectTransform>();
            fillAreaRect.anchorMin = new Vector2(0f, 0.25f);
            fillAreaRect.anchorMax = new Vector2(1f, 0.75f);
            fillAreaRect.offsetMin = new Vector2(12f, 0f);
            fillAreaRect.offsetMax = new Vector2(-12f, 0f);
            GameObject fill = new GameObject("Fill", typeof(RectTransform), typeof(Image));
            fill.transform.SetParent(fillArea.transform, false);
            RectTransform fillRect = fill.GetComponent<RectTransform>();
            fillRect.anchorMin = Vector2.zero;
            fillRect.anchorMax = Vector2.one;
            fillRect.offsetMin = fillRect.offsetMax = Vector2.zero;
            fill.GetComponent<Image>().color = _route.markingColor;

            GameObject handleArea = new GameObject("Handle area", typeof(RectTransform));
            handleArea.transform.SetParent(root.transform, false);
            RectTransform handleAreaRect = handleArea.GetComponent<RectTransform>();
            handleAreaRect.anchorMin = Vector2.zero;
            handleAreaRect.anchorMax = Vector2.one;
            handleAreaRect.offsetMin = new Vector2(12f, 0f);
            handleAreaRect.offsetMax = new Vector2(-12f, 0f);
            GameObject handle = new GameObject("Handle", typeof(RectTransform), typeof(Image));
            handle.transform.SetParent(handleArea.transform, false);
            RectTransform handleRect = handle.GetComponent<RectTransform>();
            handleRect.anchorMin = new Vector2(0f, 0.5f);
            handleRect.anchorMax = new Vector2(0f, 0.5f);
            handleRect.sizeDelta = new Vector2(28f, 46f);
            handle.GetComponent<Image>().color = Color.white;

            Slider slider = root.GetComponent<Slider>();
            slider.targetGraphic = handle.GetComponent<Image>();
            slider.fillRect = fillRect;
            slider.handleRect = handleRect;
            slider.direction = Slider.Direction.LeftToRight;
            slider.minValue = 0f;
            slider.maxValue = 1f;
            slider.value = Mathf.Clamp01(value);
            slider.onValueChanged.AddListener(v => changed(v));
            EventTrigger trigger = root.AddComponent<EventTrigger>();
            var pointerUp = new EventTrigger.Entry { eventID = EventTriggerType.PointerUp };
            pointerUp.callback.AddListener(_ => SaveSettings());
            trigger.triggers.Add(pointerUp);
            return slider;
        }

        private void OpenSettings()
        {
            _audioPanel.SetActive(false);
            _settingsPanel.SetActive(true);
            UpdateSettingsLabels();
            if (EventSystem.current != null)
                EventSystem.current.SetSelectedGameObject(_settingsPanel.GetComponentInChildren<Button>().gameObject);
        }

        private void CloseSettings()
        {
            _settingsPanel.SetActive(false);
            _audioPanel.SetActive(false);
            _confirmReset = false;
            if (_settingsStateLabel != null) _settingsStateLabel.text = "";
            if (EventSystem.current != null)
                EventSystem.current.SetSelectedGameObject(_optionsButton.gameObject.activeInHierarchy ? _optionsButton.gameObject : null);
        }

        private void OpenRouteAudio()
        {
            _settingsPanel.SetActive(false);
            _audioPanel.SetActive(true);
            UpdateRouteAudioLabels();
            if (EventSystem.current != null)
                EventSystem.current.SetSelectedGameObject(_routeCycleButton.gameObject);
        }

        private void CloseRouteAudio()
        {
            _audioPanel.SetActive(false);
            _settingsPanel.SetActive(true);
            SaveSettings();
            if (EventSystem.current != null)
                EventSystem.current.SetSelectedGameObject(_routeAudioButton.gameObject);
        }

        private void ToggleReducedMotion()
        {
            _settings.reducedMotion = !_settings.reducedMotion;
            SaveSettings();
        }

        private void ToggleFlashLimit()
        {
            _settings.limitFlashes = !_settings.limitFlashes;
            SaveSettings();
        }

        private void ToggleHighContrast()
        {
            _settings.highContrast = !_settings.highContrast;
            SaveSettings();
        }

        private void ToggleTilt()
        {
            _settings.tiltSteering = !_settings.tiltSteering;
            SaveSettings();
        }

        private void CycleTextScale()
        {
            _settings.textScale = _settings.textScale >= 1.6f ? 0.8f : _settings.textScale + 0.2f;
            SaveSettings();
        }

        private void SaveSettings()
        {
            try
            {
                _settingsStore.Save(_settings);
                _settingsStateLabel.text = "Settings saved on this device.";
            }
            catch (IOException exception)
            {
                Debug.LogError("Settings could not be saved: " + exception.Message);
                _settingsStateLabel.text = "Could not save settings. Check device storage.";
            }
            catch (UnauthorizedAccessException exception)
            {
                Debug.LogError("Settings could not be saved: " + exception.Message);
                _settingsStateLabel.text = "Could not save settings. Check device permissions.";
            }

            ApplyAccessibilitySettings();
            UpdateSettingsLabels();
        }

        private void ApplyAccessibilitySettings()
        {
            if (_input != null)
                _input.Configure(_settings.leftKey, _settings.rightKey, _settings.tiltSteering);

            for (int i = 0; i < _textLabels.Count; i++)
            {
                _textLabels[i].fontSize = Mathf.RoundToInt(_fontSizes[i] * _settings.textScale);
                _textLabels[i].color = _settings.highContrast ? Color.white : new Color(0.92f, 0.96f, 1f);
            }

            Color buttonColor = _settings.highContrast ? Color.black : new Color(0.04f, 0.1f, 0.16f, 0.9f);
            for (int i = 0; i < _buttonImages.Count; i++) _buttonImages[i].color = buttonColor;
        }

        private void UpdateSettingsLabels()
        {
            if (_settingsPanel == null) return;
            Text[] labels = _settingsPanel.GetComponentsInChildren<Text>();
            int buttonIndex = 0;
            _settingsTitleLabel.text = "ACCESSIBILITY & CONTROLS";
            if (_panelRecordsLabel != null)
                _panelRecordsLabel.text = _recordBookCorrupt
                    ? "Records are damaged. Restore a backup or reset them."
                    : "RUNS " + _recordBook.runs.Count + "  •  BEST " + _recordBook.BestDistance(_route.routeName)
                        + " m  •  CLEAN CHAIN " + _recordBook.BestCleanPassChain(_route.routeName);
            for (int i = 0; i < labels.Length; i++)
            {
                Text label = labels[i];
                if (label == _settingsTitleLabel || label == _settingsStateLabel || label == _panelRecordsLabel) continue;
                Button button = label.GetComponentInParent<Button>();
                if (button == null) continue;

                switch (buttonIndex++)
                {
                    case 0: label.text = "Reduced motion: " + (_settings.reducedMotion ? "On" : "Off"); break;
                    case 1: label.text = "Limit flashes: " + (_settings.limitFlashes ? "On" : "Off"); break;
                    case 2: label.text = "High contrast: " + (_settings.highContrast ? "On" : "Off"); break;
                    case 3: label.text = "Tilt steering: " + (_settings.tiltSteering ? "On" : "Off") + " (touch/buttons remain available)"; break;
                    case 4: label.text = "Text size: " + Mathf.RoundToInt(_settings.textScale * 100f) + "%"; break;
                    case 5: label.text = "Remap left: " + _settings.leftKey; break;
                    case 6: label.text = "Remap right: " + _settings.rightKey; break;
                    case 7: label.text = "EXPORT RECORDS"; break;
                    case 8: label.text = "RESTORE RECORDS"; break;
                    case 9: label.text = _confirmReset ? "CONFIRM DELETE RECORDS" : "RESET LOCAL RECORDS"; break;
                    case 10: label.text = "ROUTE & AUDIO"; break;
                    case 11: label.text = "DONE"; break;
                }
            }
        }

        private void CycleRoute()
        {
            int next = ((int)_settings.route + 1) % Enum.GetValues(typeof(RouteId)).Length;
            _settings.route = (RouteId)next;
            ApplyRoute(_settings.route);
            SaveSettings();
            if (!_started) _statusLabel.text = "LANE WEAVER\n" + _route.routeName.ToUpperInvariant();
            UpdateRecordsSummary();
            UpdateRouteAudioLabels();
        }

        private void ToggleMuteAll()
        {
            _settings.muteAll = !_settings.muteAll;
            _audioMixer.SetMuteAll(_settings.muteAll);
            SaveSettings();
            UpdateRouteAudioLabels();
        }

        private void ApplyRoute(RouteId routeId)
        {
            if (_route != null) Destroy(_route);
            _route = RouteDefinition.Create(routeId);
            if (_camera != null) _camera.backgroundColor = _route.skyColor;
            if (_roadMaterial != null) _roadMaterial.color = _route.roadColor;
            if (_markingMaterial != null) _markingMaterial.color = _route.markingColor;
            if (_floorMaterial != null) _floorMaterial.color = _route.sceneryColor;
            if (_backdrop != null) _backdrop.SetPalette(_route.sceneryColor, _route.markingColor, _route.skyColor);
            for (int i = 0; i < _speedLines.Length; i++)
                if (_speedLines[i] != null) _speedLines[i].GetComponent<Image>().color = _route.markingColor;
            for (int i = 0; i < _vehicleMaterials.Length; i++)
                if (_vehicleMaterials[i] != null)
                    _vehicleMaterials[i].color = _route.trafficColors[i % _route.trafficColors.Length];
            if (_audioMixer != null)
                _audioMixer.Configure(_settings.musicVolume, _settings.sfxVolume, _settings.muteAll,
                    _route.ambientToneHz, _route.ambientNoise);
            ApplyRouteQuality();
            UpdateRouteAudioLabels();
        }

        private void ApplyRouteQuality()
        {
            if (_camera == null || !Application.isMobilePlatform) return;
            Application.targetFrameRate = 60;
            QualitySettings.vSyncCount = 0;
            QualitySettings.pixelLightCount = _route.mobileQualityTier == 0 ? 0 : 1;
            QualitySettings.shadows = _route.mobileQualityTier >= 2 ? ShadowQuality.HardOnly : ShadowQuality.Disable;
            _camera.allowMSAA = _route.mobileQualityTier >= 2;
        }

        private void UpdateRouteAudioLabels()
        {
            if (_audioPanel == null) return;
            if (_audioRouteLabel != null) _audioRouteLabel.text = "CURRENT ROUTE: " + _route.routeName;
            if (_routeCycleButton != null)
                _routeCycleButton.GetComponentInChildren<Text>().text = "CHANGE ROUTE: " + _route.routeName;
            if (_musicSlider != null)
            {
                _musicSlider.SetValueWithoutNotify(_settings.musicVolume);
                _musicValueLabel.text = "Music: " + Mathf.RoundToInt(_settings.musicVolume * 100f) + "%";
            }
            if (_sfxSlider != null)
            {
                _sfxSlider.SetValueWithoutNotify(_settings.sfxVolume);
                _sfxValueLabel.text = "Effects: " + Mathf.RoundToInt(_settings.sfxVolume * 100f) + "%";
            }
            if (_muteButton != null)
                _muteButton.GetComponentInChildren<Text>().text = "Mute all: " + (_settings.muteAll ? "On" : "Off");
            if (_qualityLabel != null)
            {
                string tier = _route.mobileQualityTier == 0 ? "Low" : _route.mobileQualityTier == 1 ? "Balanced" : "High";
                _qualityLabel.text = "Mobile tier: " + tier + " · 60 FPS target; device results not measured";
            }
        }

        private void BuildSpeedLines(Transform canvas)
        {
            for (int i = 0; i < _speedLines.Length; i++)
            {
                GameObject line = new GameObject("Speed line " + i, typeof(RectTransform), typeof(Image));
                line.transform.SetParent(canvas, false);
                RectTransform rect = line.GetComponent<RectTransform>();
                bool left = i % 2 == 0;
                rect.anchorMin = rect.anchorMax = new Vector2(left ? 0f : 1f, 0.18f + (i / 2) * 0.22f);
                rect.sizeDelta = new Vector2(6f, 55f + (i % 3) * 18f);
                rect.anchoredPosition = new Vector2(left ? 95f : -95f, 0f);
                rect.localRotation = Quaternion.Euler(0f, 0f, left ? 14f : -14f);
                Image image = line.GetComponent<Image>();
                image.color = _route.markingColor;
                image.raycastTarget = false;
                line.SetActive(false);
                _speedLines[i] = line;
            }
        }

        private void UpdateSpeedEffects(float speed)
        {
            bool active = _started && !_paused && !_gameOver && !_settings.reducedMotion && speed > 32f;
            for (int i = 0; i < _speedLines.Length; i++)
                if (_speedLines[i] != null) _speedLines[i].SetActive(active);

            if (_camera == null) return;
            if (_settings.reducedMotion || !_started || _paused || _gameOver)
            {
                _shakeTime = 0f;
                _camera.transform.position = _cameraBasePosition;
                return;
            }

            _shakeTime = Mathf.Max(0f, _shakeTime - Time.unscaledDeltaTime);
            float offset = _shakeTime > 0f ? Mathf.Sin(Time.unscaledTime * 42f) * 0.07f : 0f;
            _camera.transform.position = _cameraBasePosition + Vector3.right * offset;
        }

        private void LoadRecordBook()
        {
            _recordBookStore = new RecordBookStore();
            try
            {
                _recordBook = _recordBookStore.Load();
            }
            catch (InvalidDataException exception)
            {
                _recordBook = new RecordBookData();
                _recordBookCorrupt = true;
                Debug.LogWarning("Saved records were rejected: " + exception.Message);
            }
            catch (IOException exception)
            {
                _recordBook = new RecordBookData();
                _recordBookCorrupt = true;
                Debug.LogWarning("Saved records could not be read: " + exception.Message);
            }
            catch (UnauthorizedAccessException exception)
            {
                _recordBook = new RecordBookData();
                _recordBookCorrupt = true;
                Debug.LogWarning("Saved records could not be read: " + exception.Message);
            }
        }

        private void SaveCompletedRun()
        {
            if (_recordBookCorrupt) return;

            _recordBook.runs.Add(new RunHistoryRecord
            {
                route = _route.routeName,
                distanceMeters = Mathf.Max(0, Mathf.FloorToInt(_distance)),
                cleanPassChain = _score.BestCleanPassChain,
                score = _score.Score,
                completedUtcTicks = DateTime.UtcNow.Ticks
            });
            if (_recordBook.runs.Count > 1000) _recordBook.runs.RemoveAt(0);

            try
            {
                _recordBookStore.Save(_recordBook);
            }
            catch (IOException exception)
            {
                Debug.LogError("Run records could not be saved: " + exception.Message);
                _settingsStateLabel.text = "Run ended, but records could not be saved.";
            }
            catch (UnauthorizedAccessException exception)
            {
                Debug.LogError("Run records could not be saved: " + exception.Message);
                _settingsStateLabel.text = "Run ended, but device storage is not writable.";
            }

            UpdateRecordsSummary();
            UpdateSettingsLabels();
        }

        private void UpdateRecordsSummary()
        {
            if (_recordsLabel == null || _recordBook == null) return;
            if (_recordBookCorrupt)
            {
                _recordsLabel.text = "RECORDS DAMAGED — open OPTIONS to restore or reset";
                return;
            }

            var summary = new System.Text.StringBuilder();
            summary.Append("BEST  ").Append(_recordBook.BestDistance(_route.routeName)).Append(" m     CLEAN CHAIN  ")
                .Append(_recordBook.BestCleanPassChain(_route.routeName)).Append("     RUNS  ").Append(_recordBook.runs.Count);
            int firstRecent = Mathf.Max(0, _recordBook.runs.Count - 3);
            for (int i = firstRecent; i < _recordBook.runs.Count; i++)
            {
                RunHistoryRecord run = _recordBook.runs[i];
                summary.Append('\n').Append(run.route).Append("  ·  ").Append(run.distanceMeters).Append(" m  ·  clean chain ")
                    .Append(run.cleanPassChain);
            }
            _recordsLabel.text = summary.ToString();
        }

        private void ExportRecords()
        {
            if (_recordBookCorrupt)
            {
                _settingsStateLabel.text = "Restore a valid backup or reset damaged records before exporting.";
                return;
            }

            RecordFilePicker.Export(_recordBookStore.ExportJson(_recordBook), _filePickerReceiver);
        }

        private void ImportRecords()
        {
            RecordFilePicker.Import(_filePickerReceiver);
        }

        private void ResetRecords()
        {
            if (!_confirmReset)
            {
                _confirmReset = true;
                _settingsStateLabel.text = "Press RESET again to permanently remove local records.";
                UpdateSettingsLabels();
                return;
            }

            try
            {
                _recordBookStore.Reset();
                _recordBook = new RecordBookData();
                _recordBookCorrupt = false;
                _confirmReset = false;
                _settingsStateLabel.text = "Local records reset.";
                UpdateRecordsSummary();
                UpdateSettingsLabels();
            }
            catch (IOException exception)
            {
                Debug.LogError("Records could not be reset: " + exception.Message);
                _settingsStateLabel.text = "Records could not be reset. Check device storage.";
            }
            catch (UnauthorizedAccessException exception)
            {
                Debug.LogError("Records could not be reset: " + exception.Message);
                _settingsStateLabel.text = "Records could not be reset. Check device permissions.";
            }
        }

        private void HandleRecordPickerResponse(RecordPickerResponse response)
        {
            if (response == null)
            {
                _settingsStateLabel.text = "File picker returned an invalid response.";
                return;
            }

            if (response.cancelled)
            {
                _settingsStateLabel.text = response.message;
                return;
            }

            if (!response.success)
            {
                _settingsStateLabel.text = "File operation failed: " + response.message;
                return;
            }

            if (response.operation == "import")
            {
                try
                {
                    _recordBookStore.Restore(response.contents);
                    _recordBook = _recordBookStore.Load();
                    _recordBookCorrupt = false;
                    _settingsStateLabel.text = "Records restored and validated.";
                    UpdateRecordsSummary();
                    UpdateSettingsLabels();
                }
                catch (InvalidDataException exception)
                {
                    Debug.LogWarning("Record restore was rejected: " + exception.Message);
                    _settingsStateLabel.text = "Restore rejected: " + exception.Message;
                }
                catch (IOException exception)
                {
                    Debug.LogError("Record restore failed: " + exception.Message);
                    _settingsStateLabel.text = "Restore failed. Check device storage.";
                }
                catch (UnauthorizedAccessException exception)
                {
                    Debug.LogError("Record restore failed: " + exception.Message);
                    _settingsStateLabel.text = "Restore failed. Check device permissions.";
                }
            }
            else
            {
                _settingsStateLabel.text = response.message;
            }
        }

        private bool ProcessBindingCapture()
        {
            if (!_input.IsCapturingBinding) return false;
            _input.ReadLaneChange();
            if (_input.LeftKey != _settings.leftKey || _input.RightKey != _settings.rightKey)
            {
                _settings.leftKey = _input.LeftKey;
                _settings.rightKey = _input.RightKey;
                SaveSettings();
            }

            _settingsStateLabel.text = _input.IsCapturingBinding
                ? _input.LanePrompt
                : "Control key saved.";
            return true;
        }

        private Text MakeText(Transform parent, string value, int size, TextAnchor alignment,
            Vector2 anchorMin, Vector2 anchorMax, Vector2 position, Vector2 dimensions)
        {
            GameObject gameObject = new GameObject("Label", typeof(RectTransform), typeof(Text));
            gameObject.transform.SetParent(parent, false);
            RectTransform rect = gameObject.GetComponent<RectTransform>();
            rect.anchorMin = anchorMin;
            rect.anchorMax = anchorMax;
            rect.anchoredPosition = position;
            rect.sizeDelta = dimensions;
            Text text = gameObject.GetComponent<Text>();
            text.font = Resources.GetBuiltinResource<Font>("Arial.ttf");
            text.text = value;
            text.fontSize = size;
            text.alignment = alignment;
            text.color = Color.white;
            text.fontStyle = FontStyle.Bold;
            text.horizontalOverflow = HorizontalWrapMode.Wrap;
            text.verticalOverflow = VerticalWrapMode.Overflow;
            _textLabels.Add(text);
            _fontSizes.Add(size);
            return text;
        }

        private Button MakeButton(Transform parent, string label, Vector2 anchorMin, Vector2 anchorMax,
            Vector2 position, Vector2 dimensions, UnityEngine.Events.UnityAction onClick)
        {
            GameObject gameObject = new GameObject(label + " button", typeof(RectTransform), typeof(Image), typeof(Button));
            gameObject.transform.SetParent(parent, false);
            RectTransform rect = gameObject.GetComponent<RectTransform>();
            rect.anchorMin = anchorMin;
            rect.anchorMax = anchorMax;
            rect.anchoredPosition = position;
            rect.sizeDelta = dimensions;
            Image image = gameObject.GetComponent<Image>();
            image.color = new Color(0.04f, 0.1f, 0.16f, 0.9f);
            _buttonImages.Add(image);
            Button button = gameObject.GetComponent<Button>();
            button.targetGraphic = image;
            Navigation navigation = button.navigation;
            navigation.mode = Navigation.Mode.Automatic;
            button.navigation = navigation;
            button.onClick.AddListener(onClick);
            MakeText(gameObject.transform, label, 30, TextAnchor.MiddleCenter,
                Vector2.zero, Vector2.one, Vector2.zero, Vector2.zero);
            return button;
        }

        private static GameObject CreatePrimitive(string name, PrimitiveType type, Vector3 position,
            Vector3 scale, Material material, Transform parent = null)
        {
            GameObject gameObject = GameObject.CreatePrimitive(type);
            gameObject.name = name;
            gameObject.transform.position = position;
            gameObject.transform.localScale = scale;
            if (parent != null) gameObject.transform.SetParent(parent, true);
            gameObject.GetComponent<Renderer>().sharedMaterial = material;
            RemoveCollider(gameObject);
            return gameObject;
        }

        private Material MakeMaterial(Color color)
        {
            Shader shader = Shader.Find("Universal Render Pipeline/Lit");
            if (shader == null) shader = Shader.Find("Standard");
            Material material = new Material(shader) { color = color };
            material.enableInstancing = true;
            _ownedMaterials.Add(material);
            return material;
        }

        private static void RemoveCollider(GameObject gameObject)
        {
            Collider collider = gameObject.GetComponent<Collider>();
            if (collider != null) Destroy(collider);
        }

        private void OnDestroy()
        {
            Time.timeScale = 1f;
            if (_route != null) Destroy(_route);
            for (int i = 0; i < _ownedMaterials.Count; i++)
                if (_ownedMaterials[i] != null) Destroy(_ownedMaterials[i]);
        }
    }
}
