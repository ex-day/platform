-- tools/reach/tests/station_group_case_ok_assert.sql：build_station_group.sql のあとに流す確かめ（最後に ROLLBACK）
CREATE FUNCTION pg_temp.g_expect(label text, ok boolean) RETURNS void LANGUAGE plpgsql AS $$
BEGIN
    IF ok IS NOT TRUE THEN RAISE EXCEPTION 'NG: %', label; END IF;
    RAISE NOTICE 'OK: %', label;
END $$;

-- 主は定義の最初に書いた A線の T3 の駅の場所（もとの T3。A線・B線・C線・G線）。K線の T3 の駅の場所が主でない駅の場所として入る
SELECT pg_temp.g_expect('T3 のまとまり：主でない駅の場所は K線の T3 の1つ、主はもとの T3',
    (SELECT count(*) FROM reach.build_station_group WHERE build_id = current_setting('reach.build_id')::bigint) = 1
    AND (SELECT p.id FROM reach.build_station_group g JOIN place p ON p.id = g.place_id
          WHERE g.build_id = current_setting('reach.build_id')::bigint)
        = (SELECT s.place_id FROM reach.station s JOIN reach.line l ON l.id = s.line_id WHERE l.name = 'K線' AND s.name = 'T3')
    AND (SELECT g.main_place_id FROM reach.build_station_group g WHERE g.build_id = current_setting('reach.build_id')::bigint)
        = (SELECT s.place_id FROM reach.station s JOIN reach.line l ON l.id = s.line_id WHERE l.name = 'A線' AND s.name = 'T3'));

-- 乗換の辺：K線の T3 の点と、もとの T3 の点（A線・B線・C線・G線の4つ）の間に1本ずつ、10分
SELECT pg_temp.g_expect('T3 のまとまりの乗換の辺：4本、どれも10分',
    (SELECT count(*) FROM reach.edge e
       JOIN reach.station_node a ON a.node_id = e.source JOIN reach.station sa ON sa.id = a.station_id
       JOIN reach.station_node b ON b.node_id = e.target JOIN reach.station sb ON sb.id = b.station_id
      WHERE e.build_id = current_setting('reach.build_id')::bigint AND e.kind = 'TRANSFER' AND sa.place_id <> sb.place_id
        AND e.cost = 10 AND e.reverse_cost = 10) = 4);

-- まとめていない T4 には、乗換の辺を足さない（K線の遠い T4 は、もとの T4 とつながらない）
SELECT pg_temp.g_expect('まとめていない T4：駅の場所をまたぐ乗換の辺はない',
    NOT EXISTS (SELECT 1 FROM reach.edge e
       JOIN reach.station_node a ON a.node_id = e.source JOIN reach.station sa ON sa.id = a.station_id
       JOIN reach.station_node b ON b.node_id = e.target JOIN reach.station sb ON sb.id = b.station_id
      WHERE e.build_id = current_setting('reach.build_id')::bigint AND e.kind = 'TRANSFER' AND sa.place_id <> sb.place_id
        AND sa.name = 'T4'));
ROLLBACK;
