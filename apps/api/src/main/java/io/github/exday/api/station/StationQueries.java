package io.github.exday.api.station;

import java.util.Collection;
import java.util.List;
import java.util.Optional;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Repository;

/**
 * 駅を選ぶ（F06「駅の選び方」）ための SQL。値は {@code JdbcClient} の {@code .param(...)} で全てバインドする（apps/api/AGENTS.md）。
 *
 * <p>駅は、ACTIVE で種類が「駅」の場所（1つの駅の場所は乗換できる駅のまとまり1つ）のうち、使っている到達圏のデータ
 * （ACTIVE の版）のグラフに点を持つもの（取り込んだ範囲の外の駅を候補に出さない。版がなければ候補は空。#163）。路線は計算の中の駅
 * （{@code reach.station}・{@code reach.line}。DB V3）から読む。場所は公開状態を持たないので表から読む。
 *
 * <p>同じ名前で駅の場所が分かれている駅（東京の京葉線 等）は、使っている版で1つの駅にまとめる（{@code reach.build_station_group}。
 * DB V7、#163）。名前での検索は主の駅の場所を、まわりの駅はまとまりの中のいちばん近い駅の場所を1件だけ出し、路線は
 * まとまり全部を出す。
 */
@Repository
public class StationQueries {

    /** まわりの駅を探す範囲（直線、メートル）。 */
    static final int NEARBY_RADIUS_METERS = 5000;

    // 当てはまり方：「駅」を除いた名前が同じ → で始まる → 含む。同じ順位の中は短い順、名前（文字コード）、識別子
    private static final String SEARCH_BY_NAME = """
        SELECT p.id, p.public_id, p.name,
               CASE WHEN regexp_replace(p.name, '駅$', '') = :exact THEN 0
                    WHEN regexp_replace(p.name, '駅$', '') LIKE :prefix ESCAPE '\\' THEN 1
                    ELSE 2 END AS tier
          FROM place p
         WHERE p.status = 'ACTIVE'
           AND EXISTS (SELECT 1 FROM place_kind k WHERE k.place_id = p.id AND k.kind = '駅')
           AND EXISTS (SELECT 1 FROM reach.station st
                         JOIN reach.station_node sn ON sn.station_id = st.id
                         JOIN reach.build b ON b.id = sn.build_id AND b.status = 'ACTIVE'
                        WHERE st.place_id = p.id)
           AND NOT EXISTS (SELECT 1 FROM reach.build_station_group g
                             JOIN reach.build b ON b.id = g.build_id AND b.status = 'ACTIVE'
                            WHERE g.place_id = p.id)
           AND p.name LIKE :contains ESCAPE '\\'
         ORDER BY tier, char_length(regexp_replace(p.name, '駅$', '')), p.name COLLATE "C", p.public_id COLLATE "C"
         LIMIT :limit
        """;

    // 場所の形と駅の形の最短の直線の距離。場所が駅ならその駅を先頭に。
    // 1つの駅にまとめた駅（DB V7）は、まとまりの中のいちばん近い駅の場所で1件にする（距離・範囲はその駅の場所で測り、選んだ
    // あとの計算もその駅の場所から始める。主の駅の場所で測ると、主でない駅の近くで遠く出て、乗換の分も加わるため。PR #180 のレビュー）
    private static final String NEAR_PLACE = """
        WITH c AS (
            SELECT s.id, s.public_id, s.name, round(ST_Distance(t.geom, s.geom))::integer AS distance_meters,
                   (s.id = t.id) AS self, coalesce(g.main_place_id, s.id) AS station_key
              FROM place t
              JOIN place s ON ST_DWithin(t.geom, s.geom, :radius)
              LEFT JOIN reach.build_station_group g ON g.place_id = s.id
                    AND g.build_id = (SELECT b.id FROM reach.build b WHERE b.status = 'ACTIVE')
             WHERE t.id = :placeId
               AND s.status = 'ACTIVE'
               AND EXISTS (SELECT 1 FROM place_kind k WHERE k.place_id = s.id AND k.kind = '駅')
               AND EXISTS (SELECT 1 FROM reach.station st
                             JOIN reach.station_node sn ON sn.station_id = st.id
                             JOIN reach.build b ON b.id = sn.build_id AND b.status = 'ACTIVE'
                            WHERE st.place_id = s.id)
        )
        SELECT x.id, x.public_id, x.name, x.distance_meters
          FROM (SELECT DISTINCT ON (c.station_key) c.*
                  FROM c ORDER BY c.station_key, c.self DESC, c.distance_meters, c.public_id COLLATE "C") x
         ORDER BY x.self DESC, x.distance_meters, x.public_id COLLATE "C"
         LIMIT :limit
        """;

    // 現在地は保存せず、この問い合わせの中だけで使う。1つの駅にまとめた駅は、NEAR_PLACE と同じく、いちばん近い駅の場所で1件にする
    private static final String NEAR_LOCATION = """
        WITH here AS (
            SELECT ST_SetSRID(ST_MakePoint(CAST(:longitude AS double precision), CAST(:latitude AS double precision)),
                              4326)::geography AS geom
        ),
        c AS (
            SELECT s.id, s.public_id, s.name, round(ST_Distance(h.geom, s.geom))::integer AS distance_meters,
                   coalesce(g.main_place_id, s.id) AS station_key
              FROM here h
              JOIN place s ON ST_DWithin(h.geom, s.geom, :radius)
              LEFT JOIN reach.build_station_group g ON g.place_id = s.id
                    AND g.build_id = (SELECT b.id FROM reach.build b WHERE b.status = 'ACTIVE')
             WHERE true
               AND s.status = 'ACTIVE'
               AND EXISTS (SELECT 1 FROM place_kind k WHERE k.place_id = s.id AND k.kind = '駅')
               AND EXISTS (SELECT 1 FROM reach.station st
                             JOIN reach.station_node sn ON sn.station_id = st.id
                             JOIN reach.build b ON b.id = sn.build_id AND b.status = 'ACTIVE'
                            WHERE st.place_id = s.id)
        )
        SELECT x.id, x.public_id, x.name, x.distance_meters
          FROM (SELECT DISTINCT ON (c.station_key) c.*
                  FROM c ORDER BY c.station_key, c.distance_meters, c.public_id COLLATE "C") x
         ORDER BY x.distance_meters, x.public_id COLLATE "C"
         LIMIT :limit
        """;

    // 駅を通る路線：使っている版（ACTIVE）の探索用の路線（運行系統。停車駅ごとの名前があればそれ。事業者は、その駅の
    // 路線の事業者。事業者をまたぐ直通でも、駅ごとにその駅の事業者を出す）と、使っている版のグラフに点がある N02 の路線。
    // N02 の路線のうち、版で置き換えた路線（reach.build_replaced_line）は、その駅に乗車の辺が残っているときだけ出す
    // （系統と同じ線路が二重に出ないように。F06「データの形」9、#170）。
    // 事業者・路線は一般的な呼び名で見せる（DB V5 の呼び名の表。無ければ N02 の名前）。見せる名前の順。
    // 同じ呼び名になるもの（横浜市の1号線と3号線 → ブルーライン 等）は1つにまとめる。
    // 1つの駅にまとめた駅の場所（DB V7）は、まとまりのどの駅の場所を聞かれても、まとまり全部の路線を出す（まわりの駅の候補は、
    // いちばん近い駅の場所を返すため。PR #180 のレビュー）
    private static final String LINES = """
        WITH req AS (
            SELECT p.id AS place_id, coalesce(g.main_place_id, p.id) AS station_key
              FROM place p
              LEFT JOIN reach.build_station_group g ON g.place_id = p.id
                    AND g.build_id = (SELECT b.id FROM reach.build b WHERE b.status = 'ACTIVE')
             WHERE p.id IN (:placeIds)
        ),
        y AS (
            SELECT coalesce(g.main_place_id, s.place_id) AS station_key,
                   coalesce(od.display_name, sl.operator) AS operator,
                   coalesce(st.display_name, bs.name) AS name
              FROM reach.build_service_stop st
              JOIN reach.build_service bs ON bs.id = st.build_service_id
              JOIN reach.build b ON b.id = bs.build_id AND b.status = 'ACTIVE'
              JOIN reach.station s ON s.id = st.station_id
              JOIN reach.line sl ON sl.id = s.line_id
              LEFT JOIN reach.operator_display od ON od.operator = sl.operator
              LEFT JOIN reach.build_station_group g ON g.build_id = b.id AND g.place_id = s.place_id
             WHERE coalesce(g.main_place_id, s.place_id) IN (SELECT station_key FROM req)
            UNION
            SELECT coalesce(g.main_place_id, s.place_id) AS station_key,
                   coalesce(od.display_name, l.operator) AS operator,
                   coalesce(ld.display_name, l.name) AS name
              FROM reach.station s
              JOIN reach.line l ON l.id = s.line_id
              LEFT JOIN reach.operator_display od ON od.operator = l.operator
              LEFT JOIN reach.line_display ld ON ld.operator = l.operator AND ld.name = l.name
              LEFT JOIN reach.build_station_group g ON g.place_id = s.place_id
                    AND g.build_id = (SELECT b.id FROM reach.build b WHERE b.status = 'ACTIVE')
             WHERE coalesce(g.main_place_id, s.place_id) IN (SELECT station_key FROM req)
               -- 使っている版のグラフに点がある駅（路線）だけ。N02 の更新で路線の一部だけが廃止された駅で、古い路線を出さない
               -- （版ごとに切り替える。切り戻すと前の版の路線に戻る。2026-12-01 の人の判断、#163）
               AND EXISTS (SELECT 1 FROM reach.station_node sn JOIN reach.build b ON b.id = sn.build_id AND b.status = 'ACTIVE'
                            WHERE sn.station_id = s.id)
               AND NOT EXISTS (
                   SELECT 1 FROM reach.build_replaced_line r JOIN reach.build b ON b.id = r.build_id AND b.status = 'ACTIVE'
                    WHERE r.line_id = s.line_id
                      AND NOT EXISTS (
                          SELECT 1 FROM reach.station_node sn
                            JOIN reach.edge e ON e.build_id = sn.build_id AND e.kind = 'RIDE' AND e.line_id = s.line_id
                                             AND (e.source = sn.node_id OR e.target = sn.node_id)
                           WHERE sn.build_id = r.build_id AND sn.station_id = s.id))
        )
        SELECT x.place_id, x.operator, x.name
          FROM (SELECT DISTINCT req.place_id, y.operator, y.name FROM req JOIN y ON y.station_key = req.station_key) x
         ORDER BY x.place_id, x.operator COLLATE "C", x.name COLLATE "C"
        """;

    private static final String PLACE_ID = """
        SELECT p.id FROM place p WHERE p.public_id = :publicId
        """;

    /** 駅の場所。{@code distanceMeters} は名前で探したときは使わない。 */
    record StationRow(long id, String publicId, String name, int distanceMeters) {}

    /** 駅を通る路線（見せる名前）。 */
    record LineRow(long placeId, String operator, String name) {}

    private final JdbcClient jdbcClient;

    public StationQueries(JdbcClient jdbcClient) {
        this.jdbcClient = jdbcClient;
    }

    /** {@code name} は「駅」を除き、LIKE の記号を逃がす前の、探す文字。 */
    List<StationRow> searchByName(String name, int limit) {
        String escaped = escapeLike(name);
        return jdbcClient.sql(SEARCH_BY_NAME)
            .param("exact", name)
            .param("prefix", escaped + "%")
            .param("contains", "%" + escaped + "%")
            .param("limit", limit)
            .query((rs, rowNum) -> new StationRow(rs.getLong("id"), rs.getString("public_id"), rs.getString("name"), 0))
            .list();
    }

    List<StationRow> nearPlace(long placeId, int limit) {
        return jdbcClient.sql(NEAR_PLACE)
            .param("placeId", placeId)
            .param("radius", NEARBY_RADIUS_METERS)
            .param("limit", limit)
            .query((rs, rowNum) -> new StationRow(rs.getLong("id"), rs.getString("public_id"), rs.getString("name"),
                rs.getInt("distance_meters")))
            .list();
    }

    List<StationRow> nearLocation(double latitude, double longitude, int limit) {
        return jdbcClient.sql(NEAR_LOCATION)
            .param("latitude", latitude)
            .param("longitude", longitude)
            .param("radius", NEARBY_RADIUS_METERS)
            .param("limit", limit)
            .query((rs, rowNum) -> new StationRow(rs.getLong("id"), rs.getString("public_id"), rs.getString("name"),
                rs.getInt("distance_meters")))
            .list();
    }

    List<LineRow> lines(Collection<Long> placeIds) {
        if (placeIds.isEmpty()) {
            return List.of();
        }
        return jdbcClient.sql(LINES)
            .param("placeIds", List.copyOf(placeIds))
            .query((rs, rowNum) -> new LineRow(rs.getLong("place_id"), rs.getString("operator"), rs.getString("name")))
            .list();
    }

    Optional<Long> placeId(String publicId) {
        return jdbcClient.sql(PLACE_ID).param("publicId", publicId).query(Long.class).optional();
    }

    /** LIKE の記号（{@code \}・{@code %}・{@code _}）を文字として扱う。 */
    static String escapeLike(String value) {
        return value.replace("\\", "\\\\").replace("%", "\\%").replace("_", "\\_");
    }
}
