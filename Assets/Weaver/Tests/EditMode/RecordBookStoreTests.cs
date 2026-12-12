using System;
using System.IO;
using NUnit.Framework;
using UnityEngine;
using Weaver.Persistence;

namespace Weaver.Tests.EditMode
{
    public sealed class RecordBookStoreTests
    {
        private string _root;
        private RecordBookStore _store;

        [SetUp]
        public void SetUp()
        {
            _root = Path.Combine(Path.GetTempPath(), "LaneWeaverRecords-" + Guid.NewGuid().ToString("N"));
            _store = new RecordBookStore(_root);
        }

        [TearDown]
        public void TearDown()
        {
            if (Directory.Exists(_root)) Directory.Delete(_root, true);
        }

        [Test]
        public void SaveLoadAndRestorePreserveHistory()
        {
            var records = new RecordBookData();
            records.runs.Add(new RunHistoryRecord
            {
                route = "Desert Canyon",
                distanceMeters = 1234,
                cleanPassChain = 8,
                score = 5600,
                completedUtcTicks = DateTime.UtcNow.Ticks
            });

            _store.Save(records);
            RecordBookData loaded = _store.Load();
            Assert.AreEqual(1234, loaded.BestDistance("Desert Canyon"));
            Assert.AreEqual(8, loaded.BestCleanPassChain("Desert Canyon"));
            Assert.AreEqual(5600, loaded.runs[0].score);

            string exported = _store.ExportJson(loaded);
            _store.Reset();
            _store.Restore(exported);
            Assert.AreEqual(1, _store.Load().runs.Count);
        }

        [Test]
        public void TamperingAndInvalidRecordsAreRejected()
        {
            var records = new RecordBookData();
            records.runs.Add(new RunHistoryRecord { route = "Desert Canyon", distanceMeters = 20 });
            string exported = RecordBookStore.Export(records);
            RecordBookEnvelope envelope = JsonUtility.FromJson<RecordBookEnvelope>(exported);
            envelope.payload = envelope.payload.Replace("\"distanceMeters\":20", "\"distanceMeters\":21");
            string tampered = JsonUtility.ToJson(envelope);

            Assert.Throws<InvalidDataException>(() => RecordBookStore.Import(tampered));
            Assert.Throws<InvalidDataException>(() => RecordBookStore.Import("{"));
            Assert.Throws<InvalidDataException>(() => RecordBookStore.Export(new RecordBookData
            {
                schemaVersion = 2
            }));
        }

        [Test]
        public void ResetRemovesLocalRecordFile()
        {
            _store.Save(new RecordBookData());
            _store.Reset();
            Assert.AreEqual(0, _store.Load().runs.Count);
        }
    }
}
