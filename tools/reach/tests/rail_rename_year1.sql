-- tools/reach/tests/rail_rename_year1.sql
-- build_rail.sql の駅の名寄せ（N02 の更新での名前の変更）を確かめる、小さな N02 の形のデータの1年目（PR #181 のレビュー）。
-- apps/api の SampleDataIntegrationTest が、このファイル → build_rail.sql → rail_rename_year2.sql → build_rail.sql →
-- station_changes.sql → rail_rename_assert.sql をつないで、1つのトランザクションで流す（最後に ROLLBACK）。
--
-- 事業者「テスト改名鉄道」。X線 イ–ロ（東西）、Y線 ロ–ハ（南北）。ロは X線と Y線の駅のまとまり（N02 のグループ G2）。
-- 駅は 100 m ほどの線、区間は駅の線と駅の間の線（N02 と同じく、駅の線は区間の1つと同じ形）。座標は JGD2011（SRID 6668）
BEGIN;

INSERT INTO reach.build (version, status) VALUES ('test.rail.1', 'BUILDING');
SELECT set_config('reach.build_id', (SELECT id FROM reach.build WHERE version = 'test.rail.1')::text, true);
SELECT set_config('reach.n02_year', '2090', true);
SELECT set_config('reach.transfer_minutes', '10', true);

-- reach_build.py の load_n02 と同じ一時の表
CREATE TEMP TABLE n02_station (
  id serial PRIMARY KEY, rail_class text NOT NULL, operator_type text NOT NULL, line_name text NOT NULL,
  operator text NOT NULL, station_name text NOT NULL, station_code text NOT NULL, group_code text NOT NULL,
  geom geometry(LineString, 6668) NOT NULL);
CREATE TEMP TABLE n02_section (
  id serial PRIMARY KEY, rail_class text NOT NULL, operator_type text NOT NULL, line_name text NOT NULL,
  operator text NOT NULL, geom geometry(LineString, 6668) NOT NULL);

-- 年度ごとの駅（名前・駅コード・グループ・線）。2年目は rail_rename_year2.sql で名前を変えて入れ直す
CREATE TEMP TABLE t_rail_station (key text PRIMARY KEY, line text, name text, code text, grp text, wkt text);
INSERT INTO t_rail_station VALUES
  ('X1', 'X線', 'イ', 'RN-X1', 'G1', 'LINESTRING(141.100 38.100, 141.101 38.100)'),
  ('X2', 'X線', 'ロ', 'RN-X2', 'G2', 'LINESTRING(141.119 38.100, 141.120 38.100)'),
  ('Y2', 'Y線', 'ロ', 'RN-Y2', 'G2', 'LINESTRING(141.1205 38.100, 141.1205 38.101)'),
  ('Y3', 'Y線', 'ハ', 'RN-Y3', 'G3', 'LINESTRING(141.1205 38.119, 141.1205 38.120)');

INSERT INTO n02_station (rail_class, operator_type, line_name, operator, station_name, station_code, group_code, geom)
-- イの駅の線だけ、座標に細かい揺れを入れる（区間とは 1e-13 度ずれる。N02-24 の飯田橋と同じ。build_rail.sql は丸めて比べる）
SELECT '11', '4', line, 'テスト改名鉄道', name, code, grp,
       ST_GeomFromText(replace(wkt, '141.100 38.100', '141.1000000000001 38.100'), 6668) FROM t_rail_station;
INSERT INTO n02_section (rail_class, operator_type, line_name, operator, geom)
SELECT '11', '4', line, 'テスト改名鉄道', ST_GeomFromText(wkt, 6668) FROM t_rail_station
UNION ALL SELECT '11', '4', 'X線', 'テスト改名鉄道', ST_GeomFromText('LINESTRING(141.101 38.100, 141.119 38.100)', 6668)
UNION ALL SELECT '11', '4', 'Y線', 'テスト改名鉄道', ST_GeomFromText('LINESTRING(141.1205 38.101, 141.1205 38.119)', 6668);
