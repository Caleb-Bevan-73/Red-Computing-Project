# Maintenance tooling only: the Swift app consumes its prepared resources and does not execute this module.
# Maintenance inputs and outputs are separate from the app’s offline resource-reading path.
"""Write the app's relational, read-only GPU database atomically."""
import sqlite3


# Build a sibling SQLite artifact, validate its tables and foreign keys, then publish it after the
# transaction commits.
def write_database(path, catalog, studies, measurements):
    # Assemble and validate a sibling file before replacing the app's database.
    # A failed import must not publish a partially written resource.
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
            # Bind in schema column order rather than each input dict's insertion
            # order. Missing optional values become SQL NULL through row.get below.
            columns = [r[1] for r in db.execute(f'PRAGMA table_info({table})')]
            db.executemany(f'INSERT INTO {table} VALUES ({",".join("?" for _ in columns)})',
                           [tuple(row.get(k) for k in columns) for row in rows])
        for study in studies:
            # Preserve display order explicitly; SQL row order alone is not an
            # ordering contract for each study's resolutions and configurations.
            for kind in ['resolutions', 'configurations']:
                db.executemany('INSERT INTO study_option VALUES (?, ?, ?, ?)',
                               [(study['id'], kind, i, value) for i, value in enumerate(study[kind])])
        assert db.execute('PRAGMA integrity_check').fetchone()[0] == 'ok'
        assert not db.execute('PRAGMA foreign_key_check').fetchall()
    # Publish after the transaction context has committed, so the app's resource
    # path never points to this import's partially populated database.
    temporary.replace(path)
