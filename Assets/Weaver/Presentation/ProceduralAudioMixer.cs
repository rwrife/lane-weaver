using UnityEngine;

namespace Weaver.Presentation
{
    public sealed class ProceduralAudioMixer : MonoBehaviour
    {
        private const int SampleRate = 22050;
        private AudioSource _music;
        private AudioSource _engine;
        private AudioSource _effects;
        private AudioClip _ambientClip;
        private AudioClip _engineClip;
        private AudioClip _passByClip;
        private AudioClip _laneChangeClip;
        private float _musicVolume;
        private float _sfxVolume;
        private bool _muted;
        private bool _running;

        public void Configure(float musicVolume, float sfxVolume, bool muted, float ambientToneHz, float ambientNoise)
        {
            if (_music != null)
            {
                _music.Stop();
                _engine.Stop();
                Destroy(_ambientClip);
                Destroy(_engineClip);
                Destroy(_passByClip);
                Destroy(_laneChangeClip);
            }
            else
            {
                _music = CreateSource(true);
                _engine = CreateSource(true);
                _effects = CreateSource(false);
            }

            _musicVolume = Mathf.Clamp01(musicVolume);
            _sfxVolume = Mathf.Clamp01(sfxVolume);
            _muted = muted;
            _ambientClip = CreateTone("Original route ambience", ambientToneHz, 2f, ambientNoise);
            _engineClip = CreateTone("Original engine loop", 72f, 0.5f, 0.22f);
            _passByClip = CreateSweep("Original pass-by", 0.32f, 780f, 150f);
            _laneChangeClip = CreateSweep("Original lane feedback", 0.09f, 520f, 360f);
            _music.clip = _ambientClip;
            _music.volume = _musicVolume;
            _music.loop = true;
            _music.Play();
            _engine.clip = _engineClip;
            _engine.volume = 0f;
            _engine.loop = true;
            _engine.Play();
            ApplyMute();
        }

        public void SetMusicVolume(float value)
        {
            _musicVolume = Mathf.Clamp01(value);
            if (_music != null) _music.volume = _musicVolume;
            ApplyMute();
        }

        public void SetSfxVolume(float value)
        {
            _sfxVolume = Mathf.Clamp01(value);
            UpdateEngineVolume();
        }

        public void SetMuteAll(bool muted)
        {
            _muted = muted;
            ApplyMute();
        }

        public void SetEngineSpeed(float speed, bool running)
        {
            _running = running;
            if (_engine != null)
            {
                _engine.pitch = Mathf.Lerp(0.82f, 1.65f, Mathf.InverseLerp(18f, 42f, speed));
                UpdateEngineVolume();
            }
        }

        public void PlayPassBy()
        {
            if (!_muted && _effects != null) _effects.PlayOneShot(_passByClip, _sfxVolume);
        }

        public void PlayLaneChange()
        {
            if (!_muted && _effects != null) _effects.PlayOneShot(_laneChangeClip, _sfxVolume * 0.55f);
        }

        private AudioSource CreateSource(bool loop)
        {
            AudioSource source = gameObject.AddComponent<AudioSource>();
            source.playOnAwake = false;
            source.loop = loop;
            source.spatialBlend = 0f;
            source.dopplerLevel = 0f;
            return source;
        }

        private AudioClip CreateTone(string name, float frequency, float seconds, float noiseMix)
        {
            int count = Mathf.RoundToInt(SampleRate * seconds);
            float[] samples = new float[count];
            for (int i = 0; i < count; i++)
            {
                float phase = 2f * Mathf.PI * i / SampleRate;
                float tone = Mathf.Sin(phase * frequency) * 0.65f + Mathf.Sin(phase * frequency * 1.5f) * 0.2f;
                float noise = Mathf.Sin(i * 12.9898f + frequency * 78.233f) * Mathf.Sin(i * 0.017f);
                samples[i] = Mathf.Clamp((tone * (1f - noiseMix) + noise * noiseMix) * 0.18f, -1f, 1f);
            }

            AudioClip clip = AudioClip.Create(name, count, 1, SampleRate, false);
            clip.SetData(samples, 0);
            return clip;
        }

        private AudioClip CreateSweep(string name, float seconds, float startHz, float endHz)
        {
            int count = Mathf.RoundToInt(SampleRate * seconds);
            float[] samples = new float[count];
            for (int i = 0; i < count; i++)
            {
                float progress = (float)i / count;
                float frequency = Mathf.Lerp(startHz, endHz, progress);
                float envelope = Mathf.Sin(Mathf.PI * progress);
                samples[i] = Mathf.Sin(2f * Mathf.PI * frequency * i / SampleRate) * envelope * 0.35f;
            }

            AudioClip clip = AudioClip.Create(name, count, 1, SampleRate, false);
            clip.SetData(samples, 0);
            return clip;
        }

        private void UpdateEngineVolume()
        {
            if (_engine != null) _engine.volume = _muted || !_running ? 0f : _sfxVolume * 0.22f;
        }

        private void ApplyMute()
        {
            if (_music != null) _music.volume = _muted ? 0f : _musicVolume;
            UpdateEngineVolume();
        }

        private void OnDestroy()
        {
            if (_music != null)
            {
                Destroy(_ambientClip);
                Destroy(_engineClip);
                Destroy(_passByClip);
                Destroy(_laneChangeClip);
            }
        }
    }
}
