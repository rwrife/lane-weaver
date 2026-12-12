using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Security.Cryptography;
using System.Text;
using UnityEngine;

namespace Weaver.Persistence
{
    [Serializable]
    public sealed class RunHistoryRecord
    {
        public string route;
        public int distanceMeters;
        public int cleanPassChain;
        public int score;
        public long completedUtcTicks;
    }

    [Serializable]
    public sealed class RecordBookData
    {
        public int schemaVersion = 1;
        public List<RunHistoryRecord> runs = new List<RunHistoryRecord>();

        public int BestDistance(string route)
        {
            int best = 0;
            for (int i = 0; i < runs.Count; i++)
                if (runs[i].route == route) best = Math.Max(best, runs[i].distanceMeters);
            return best;
        }

        public int BestCleanPassChain(string route)
        {
            int best = 0;
            for (int i = 0; i < runs.Count; i++)
                if (runs[i].route == route) best = Math.Max(best, runs[i].cleanPassChain);
            return best;
        }
    }

    [Serializable]
    public sealed class RecordBookEnvelope
    {
        public string payload;
        public string checksum;
    }

    public sealed class RecordBookStore
    {
        private const int CurrentSchemaVersion = 1;
        private const int MaxRunHistory = 1000;
        private const int MaxFileCharacters = 1024 * 1024;
        private const string FileName = "records.json";
        private readonly string _path;

        public RecordBookStore(string rootPath = null)
        {
            _path = Path.Combine(rootPath ?? Application.persistentDataPath, FileName);
        }

        public RecordBookData Load()
        {
            if (!File.Exists(_path)) return new RecordBookData();
            if (new FileInfo(_path).Length > MaxFileCharacters)
                throw new InvalidDataException("Record file exceeds the 1 MB size limit.");
            return Import(File.ReadAllText(_path));
        }

        public void Save(RecordBookData records)
        {
            Validate(records);
            string directory = Path.GetDirectoryName(_path);
            if (!Directory.Exists(directory)) Directory.CreateDirectory(directory);

            string temporaryPath = _path + ".tmp";
            File.WriteAllText(temporaryPath, Export(records));
            if (File.Exists(_path)) File.Replace(temporaryPath, _path, null);
            else File.Move(temporaryPath, _path);
        }

        public string ExportJson(RecordBookData records)
        {
            return Export(records);
        }

        public void Restore(string json)
        {
            Save(Import(json));
        }

        public void Reset()
        {
            if (File.Exists(_path)) File.Delete(_path);
        }

        public static string Export(RecordBookData records)
        {
            Validate(records);
            string payload = JsonUtility.ToJson(records);
            return JsonUtility.ToJson(new RecordBookEnvelope
            {
                payload = payload,
                checksum = Hash(payload)
            }, true);
        }

        public static RecordBookData Import(string json)
        {
            if (string.IsNullOrWhiteSpace(json)) throw new InvalidDataException("Record file is empty.");
            if (json.Length > MaxFileCharacters) throw new InvalidDataException("Record file exceeds the 1 MB size limit.");

            try
            {
                RecordBookEnvelope envelope = JsonUtility.FromJson<RecordBookEnvelope>(json);
                if (envelope == null || string.IsNullOrEmpty(envelope.payload) || string.IsNullOrEmpty(envelope.checksum))
                    throw new InvalidDataException("Record file envelope is invalid.");
                if (!string.Equals(Hash(envelope.payload), envelope.checksum, StringComparison.Ordinal))
                    throw new InvalidDataException("Record checksum mismatch.");

                RecordBookData records = JsonUtility.FromJson<RecordBookData>(envelope.payload);
                Validate(records);
                return records;
            }
            catch (ArgumentException exception)
            {
                throw new InvalidDataException("Record file contains malformed JSON.", exception);
            }
        }

        private static void Validate(RecordBookData records)
        {
            if (records == null || records.schemaVersion != CurrentSchemaVersion || records.runs == null || records.runs.Count > MaxRunHistory)
                throw new InvalidDataException("Unsupported or invalid record schema.");

            for (int i = 0; i < records.runs.Count; i++)
            {
                RunHistoryRecord run = records.runs[i];
                if (run == null || string.IsNullOrWhiteSpace(run.route) || run.route.Length > 64
                    || run.distanceMeters < 0 || run.cleanPassChain < 0 || run.score < 0)
                    throw new InvalidDataException("Invalid run record at index " + i.ToString(CultureInfo.InvariantCulture) + ".");
            }
        }

        private static string Hash(string payload)
        {
            using (SHA256 sha = SHA256.Create())
            {
                byte[] hash = sha.ComputeHash(Encoding.UTF8.GetBytes(payload));
                var result = new StringBuilder(hash.Length * 2);
                for (int i = 0; i < hash.Length; i++)
                    result.Append(hash[i].ToString("x2", CultureInfo.InvariantCulture));
                return result.ToString();
            }
        }
    }
}
