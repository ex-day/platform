-- tools/reach/tests/station_group_case_separate_assert.sql：separate に書いた K2線の T3 はまとまりに入らず、乗換の辺もない
CREATE FUNCTION pg_temp.g_expect(label text, ok boolean) RETURNS void LANGUAGE plpgsql AS $$
BEGIN
    IF ok IS NOT TRUE THEN RAISE EXCEPTION 'NG: %', label; END IF;
    RAISE NOTICE 'OK: %', label;
END $$;
SELECT pg_temp.g_expect('separate の駅の場所はまとまりに入らない（まとまりは K線の T3 の1行だけ）',
    (SELECT count(*) FROM reach.build_station_group WHERE build_id = current_setting('reach.build_id')::bigint) = 1
    AND NOT EXISTS (SELECT 1 FROM reach.build_station_group g JOIN reach.station s ON s.place_id = g.place_id
                      JOIN reach.line l ON l.id = s.line_id WHERE l.name = 'K2線'));
SELECT pg_temp.g_expect('separate の駅の場所へは乗換の辺を足さない',
    NOT EXISTS (SELECT 1 FROM reach.edge e
       JOIN reach.station_node a ON a.node_id = e.source JOIN reach.station sa ON sa.id = a.station_id
       JOIN reach.station_node b ON b.node_id = e.target JOIN reach.station sb ON sb.id = b.station_id
       JOIN reach.line la ON la.id = sa.line_id JOIN reach.line lb ON lb.id = sb.line_id
      WHERE e.build_id = current_setting('reach.build_id')::bigint AND e.kind = 'TRANSFER' AND 'K2線' IN (la.name, lb.name)));
ROLLBACK;
