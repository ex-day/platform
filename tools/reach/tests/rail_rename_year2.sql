-- tools/reach/tests/rail_rename_year2.sql：rail_rename_year1.sql の2年目。1年目の版を比べる版にして、2年目の版を作り始める
-- 名前の変更：
-- - Y線のロ → ニ（駅のまとまり G2 の一部の路線だけ。駅の場所は X線のロから決まり、同じ駅の場所・同じ路線で名前だけが違う）
-- - Y線のハ → ホ（まとまりの全部。同じ名前の駅の場所がないので、駅の場所も新しくなる）
-- 駅コードも年度で変える（N02 は年度で駅コードが変わることがある）
SELECT set_config('reach.base_build_id', current_setting('reach.build_id'), true);
DROP TABLE n02_station, n02_section, n02_match, n02_group, section_end, node_map, section_edge;

INSERT INTO reach.build (version, status) VALUES ('test.rail.2', 'BUILDING');
SELECT set_config('reach.build_id', (SELECT id FROM reach.build WHERE version = 'test.rail.2')::text, true);
SELECT set_config('reach.n02_year', '2091', true);

UPDATE t_rail_station SET name = 'ニ' WHERE key = 'Y2';
UPDATE t_rail_station SET name = 'ホ' WHERE key = 'Y3';
UPDATE t_rail_station SET code = code || '-2091';

CREATE TEMP TABLE n02_station (
  id serial PRIMARY KEY, rail_class text NOT NULL, operator_type text NOT NULL, line_name text NOT NULL,
  operator text NOT NULL, station_name text NOT NULL, station_code text NOT NULL, group_code text NOT NULL,
  geom geometry(LineString, 6668) NOT NULL);
CREATE TEMP TABLE n02_section (
  id serial PRIMARY KEY, rail_class text NOT NULL, operator_type text NOT NULL, line_name text NOT NULL,
  operator text NOT NULL, geom geometry(LineString, 6668) NOT NULL);
INSERT INTO n02_station (rail_class, operator_type, line_name, operator, station_name, station_code, group_code, geom)
-- イの駅の線だけ、座標に細かい揺れを入れる（区間とは 1e-13 度ずれる。N02-24 の飯田橋と同じ。build_rail.sql は丸めて比べる）
SELECT '11', '4', line, 'テスト改名鉄道', name, code, grp,
       ST_GeomFromText(replace(wkt, '141.100 38.100', '141.1000000000001 38.100'), 6668) FROM t_rail_station;
INSERT INTO n02_section (rail_class, operator_type, line_name, operator, geom)
SELECT '11', '4', line, 'テスト改名鉄道', ST_GeomFromText(wkt, 6668) FROM t_rail_station
UNION ALL SELECT '11', '4', 'X線', 'テスト改名鉄道', ST_GeomFromText('LINESTRING(141.101 38.100, 141.119 38.100)', 6668)
UNION ALL SELECT '11', '4', 'Y線', 'テスト改名鉄道', ST_GeomFromText('LINESTRING(141.1205 38.101, 141.1205 38.119)', 6668);
