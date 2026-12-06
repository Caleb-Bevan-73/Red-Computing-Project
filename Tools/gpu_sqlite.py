"""Write the app's relational, read-only GPU database atomically."""
import sqlite3


def write_database(path, catalog, studies, measurements):
    temporary = path.with_suffix('.building')
    temporary.unlink(missing_ok=True)
    with sqlite3.connect(temporary) as db:
        db.executescript('''
            PRAGMA foreign_keys = ON;
            PRAGMA user_version = 2;
            CREATE TABLE gpu (
                id TEXT PRIMARY KEY, name TEXT NOT NULL, vendor TEXT NOT NULL,
                architecture TEXT NOT NULL, category TEXT NOT NULL,
                mobile INTEGER NOT NULL, year INTEGER, memoryGB REAL,
                memoryType TEXT, powerW REAL, sourceURL TEXT NOT NULL, aggregate INTEGER);
            CREATE TABLE study (
                id TEXT PRIMARY KEY, mode TEXT NOT NULL, title TEXT NOT NULL,
                unit TEXT NOT NULL, sourceURL TEXT NOT NULL, notes TEXT NOT NULL, published TEXT NOT NULL);
            CREATE TABLE study_option (
                studyID TEXT REFERENCES study(id), kind TEXT, ordinal INTEGER, value TEXT,
                PRIMARY KEY(studyID, kind, ordinal));
            CREATE TABLE measurement (
                id TEXT PRIMARY KEY, gpuID TEXT NOT NULL REFERENCES gpu(id),
                studyID TEXT NOT NULL REFERENCES study(id), value REAL NOT NULL CHECK(value > 0),
                resolution TEXT NOT NULL, configuration TEXT NOT NULL, context TEXT NOT NULL,
                low REAL, sourceURL TEXT, estimated INTEGER, estimateMethod TEXT);
            CREATE INDEX measurement_lookup ON measurement(studyID, resolution, configuration);
            CREATE INDEX measurement_gpu ON measurement(gpuID);
        ''')
        for table, rows in [('gpu', catalog), ('study', studies), ('measurement', measurements)]:
            columns = [r[1] for r in db.execute(f'PRAGMA table_info({table})')]
            db.executemany(f'INSERT INTO {table} VALUES ({",".join("?" for _ in columns)})',
                           [tuple(row.get(k) for k in columns) for row in rows])
        for study in studies:
            for kind in ['resolutions', 'configurations']:
                db.executemany('INSERT INTO study_option VALUES (?, ?, ?, ?)',
                               [(study['id'], kind, i, value) for i, value in enumerate(study[kind])])
        assert db.execute('PRAGMA integrity_check').fetchone()[0] == 'ok'
        assert not db.execute('PRAGMA foreign_key_check').fetchall()
    temporary.replace(path)
