-- One row holds a whole space: its last number, and the bundles since the last full copy, one behind the other in `tail`,
-- each as `|number:when:bundle`. So a device's bundle costs one row written, and nothing is deleted in normal use.
CREATE TABLE IF NOT EXISTS spaces (
  id TEXT PRIMARY KEY,
  token TEXT NOT NULL,      -- a hash of what the devices write with
  made INTEGER NOT NULL,    -- day
  used INTEGER NOT NULL,    -- day of the last write
  writes INTEGER NOT NULL,  -- rows written on that day
  shared INTEGER NOT NULL,  -- 1 once a second device has taken the code
  n INTEGER NOT NULL,       -- number of the last bundle
  upto INTEGER NOT NULL,    -- up to which number the full copy knows all
  copy TEXT NOT NULL,       -- which full copy: that of the rows in `parts` that count
  parts INTEGER NOT NULL,
  tail TEXT NOT NULL
) WITHOUT ROWID;
CREATE TABLE IF NOT EXISTS parts (
  space TEXT NOT NULL,
  k INTEGER NOT NULL,
  copy TEXT NOT NULL,
  body TEXT NOT NULL,
  PRIMARY KEY (space, k)
) WITHOUT ROWID;
-- The space's secret for a second device, sealed with the code that one types.
CREATE TABLE IF NOT EXISTS pairs (id TEXT PRIMARY KEY, space TEXT NOT NULL, until INTEGER NOT NULL, body TEXT NOT NULL) WITHOUT ROWID;
-- Which rooms there are, so that a wrong code wakes nothing.
CREATE TABLE IF NOT EXISTS rooms (id TEXT PRIMARY KEY, until INTEGER NOT NULL) WITHOUT ROWID;
-- What an address has used up on a day: `who` is a keyed hash of kind, day and address.
CREATE TABLE IF NOT EXISTS counts (day INTEGER NOT NULL, who TEXT NOT NULL, n INTEGER NOT NULL, PRIMARY KEY (day, who)) WITHOUT ROWID;
