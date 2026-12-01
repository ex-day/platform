package io.github.exday.api.detour;

import static org.assertj.core.api.Assertions.assertThat;

import io.github.exday.api.DbApiTestSupport;
import java.util.List;
import java.util.Map;
import org.junit.jupiter.api.Test;

/**
 * 寄り道の到達圏（F06。GET /detour/reach・GET /detour/reach/places）のテスト。
 *
 * <p>データはサンプルデータ（db/sample/R__sample_data.sql）の手で作った版（sample.1）：
 * 根岸線 横浜〜桜木町 3分・桜木町〜石川町 2.7分、東海道線 横浜〜鶴見 10.5分、横浜線 横浜〜小机 13.5分、ブルーライン 横浜〜桜木町 4分、
 * 探索用の路線の京浜東北線 鶴見〜横浜〜桜木町〜石川町（同じ分で、横浜で乗換なし。DB V6）、
 * 乗換10分（待ちを含む）、行き・帰りそれぞれの最初の乗車の待ち5分。歩き：桜木町 → 汽車道2分・みなとみらい3分・大岡川5分、横浜 → みなとみらい8分、
 * 石川町 → 大岡川12分・山下公園14分・氷川丸15分、小机 → 小机城址（推定の到達点12分・代表点9分。公式の行き方は到達点まで15分）、
 * 鶴見 → 鶴見の坂A 8分・B 13分・C 12分。
 */
class DetourReachApiTest extends DbApiTestSupport {

    private static final String SAKURAGICHO = sid("place:sakuragicho");
    private static final String YOKOHAMA = sid("place:yokohama-st");
    private static final String TSURUMI = sid("place:tsurumi-st");
    private static final String KOZUKUE = sid("place:kozukue-st");

    @SuppressWarnings("unchecked")
    private static List<Map<String, Object>> items(Map<String, Object> page) {
        return (List<Map<String, Object>>) page.get("items");
    }

    @SuppressWarnings("unchecked")
    private static Map<String, Object> places(Map<String, Object> reach) {
        return (Map<String, Object>) reach.get("places");
    }

    @SuppressWarnings("unchecked")
    private static List<Object> names(List<Map<String, Object>> items) {
        return items.stream().map(i -> ((Map<String, Object>) i.get("place")).get("name")).toList();
    }

    @SuppressWarnings("unchecked")
    private static List<Object> bandMinimums(Map<String, Object> reach) {
        return ((List<Map<String, Object>>) reach.get("bands")).stream().map(b -> b.get("minStayMinutes")).toList();
    }

    @Test
    void 戻るときは過ごせる時間の長い順に寄れる場所を返す() {
        var reach = okJson("/detour/reach?from=" + SAKURAGICHO + "&t=60");
        assertThat(reach).containsEntry("kind", "reachable").containsEntry("directMinutes", 0);
        @SuppressWarnings("unchecked")
        var condition = (Map<String, Object>) reach.get("condition");
        assertThat(condition).containsEntry("minutes", 60).containsEntry("end", Map.of("kind", "return"));
        assertThat(condition.get("from")).isEqualTo(Map.of(
            "place", Map.of("id", SAKURAGICHO, "name", "桜木町駅"),
            "lines", List.of(Map.of("operator", "JR東日本", "name", "京浜東北線"),
                Map.of("operator", "JR東日本", "name", "根岸線"),
                Map.of("operator", "横浜市営地下鉄", "name", "ブルーライン"))));

        var items = items(places(reach));
        // 汽車道：60 − 2 − 2。山下公園：石川町まで 2.7＋5、歩き14分 → 行き 22・帰り 22。氷川丸は 14分で下限の15分に届かない。
        // 市区町村・駅の場所は出さない
        assertThat(names(items)).containsExactly("汽車道", "みなとみらい", "大岡川", "山下公園");
        assertThat(items.get(0)).containsEntry("stayMinutes", 56).containsEntry("outboundMinutes", 2)
            .containsEntry("returnMinutes", 2).containsEntry("kinds", List.of("遊歩道"))
            .containsEntry("access", Map.of("station", Map.of("id", SAKURAGICHO, "name", "桜木町駅"),
                "mode", "walk", "minutes", 2, "estimated", true));
        assertThat(items.get(3)).containsEntry("stayMinutes", 16).containsEntry("outboundMinutes", 22)
            .containsEntry("returnMinutes", 22);
        @SuppressWarnings("unchecked")
        var access = (Map<String, Object>) items.get(3).get("access");
        assertThat(access).containsEntry("station", Map.of("id", sid("place:ishikawacho"), "name", "石川町駅"));
        assertThat(items.get(0)).containsEntry("position", Map.of("type", "Point", "coordinates", List.of(139.6318, 35.4518)));
        assertThat(places(reach)).doesNotContainKey("nextCursor");
        // 移動を始める駅で過ごせる時間は 60分。60分以上の帯は「より長い」ときだけなので、15・30 の2つ
        assertThat(bandMinimums(reach)).containsExactly(15, 30);
    }

    @Test
    void 続きはカーソルで最後まで読める() {
        var first = places(okJson("/detour/reach?from=" + SAKURAGICHO + "&t=60&limit=2"));
        assertThat(names(items(first))).containsExactly("汽車道", "みなとみらい");
        var cursor = (String) first.get("nextCursor");
        assertThat(cursor).matches("^[0-9A-Za-z_-]{16,256}$");

        var second = okJson("/detour/reach/places?from=" + SAKURAGICHO + "&t=60&after=" + cursor + "&limit=2");
        assertThat(names(items(second))).containsExactly("大岡川", "山下公園");
        assertThat(second).doesNotContainKey("nextCursor").doesNotContainKey("bands");
    }

    @Test
    void 条件が違う_読めない_版や設定が変わったカーソルは400() {
        var cursor = (String) places(okJson("/detour/reach?from=" + SAKURAGICHO + "&t=60&limit=1")).get("nextCursor");
        assertThat(getJson("/detour/reach/places?from=" + SAKURAGICHO + "&t=75&after=" + cursor).getStatusCode().value())
            .isEqualTo(400);
        assertThat(getJson("/detour/reach/places?from=" + SAKURAGICHO + "&t=60&to=none&after=" + cursor)
            .getStatusCode().value()).isEqualTo(400);
        assertThat(getJson("/detour/reach/places?from=" + YOKOHAMA + "&t=60&after=" + cursor).getStatusCode().value())
            .isEqualTo(400);
        assertThat(getJson("/detour/reach/places?from=" + SAKURAGICHO + "&t=60&after=AAAAAAAAAAAAAAAAAAAA")
            .getStatusCode().value()).isEqualTo(400);

        // 到達圏のデータの版が切り替わったら、前の版のカーソルは使えない（画面は最初から読み直す）
        jdbc.sql("UPDATE reach.build SET version = 'sample.2'").update();
        assertThat(getJson("/detour/reach/places?from=" + SAKURAGICHO + "&t=60&after=" + cursor).getStatusCode().value())
            .isEqualTo(400);
    }

    @Test
    void 寄り道先で終わるときは帰りを0にする() {
        var reach = okJson("/detour/reach?from=" + SAKURAGICHO + "&t=30&to=none");
        assertThat(reach).containsEntry("kind", "reachable").containsEntry("directMinutes", 0);
        @SuppressWarnings("unchecked")
        var condition = (Map<String, Object>) reach.get("condition");
        assertThat(condition).containsEntry("end", Map.of("kind", "stop"));
        var items = items(places(reach));
        // 汽車道：30 − 2。みなとみらい：30 − 3。大岡川：30 − 5。山下公園：30 − 22 は 8分で出ない
        assertThat(names(items)).containsExactly("汽車道", "みなとみらい", "大岡川");
        assertThat(items.get(0)).containsEntry("stayMinutes", 28).containsEntry("returnMinutes", 0);
        assertThat(bandMinimums(reach)).containsExactly(15);
    }

    @Test
    void 別の駅へ向かうときは到着の駅までの帰りを引く() {
        var reach = okJson("/detour/reach?from=" + SAKURAGICHO + "&t=60&to=" + TSURUMI);
        // 桜木町 → 鶴見：京浜東北線（探索用の路線。根岸線と東海道線をまたいで乗換なし）3＋10.5＋5（待ち）＝ 18.5 → 19分
        assertThat(reach).containsEntry("kind", "reachable").containsEntry("directMinutes", 19);
        @SuppressWarnings("unchecked")
        var end = (Map<String, Object>) ((Map<String, Object>) reach.get("condition")).get("end");
        assertThat(end).containsEntry("kind", "station");
        var items = items(places(reach));
        // 汽車道：行き 2、帰り 2＋18.5 → 21、過ごせる 37。鶴見の坂A：行き 18.5＋8 → 27、帰り 8、過ごせる 25（到着の駅のまわり）。
        // 鶴見の坂C：行き 18.5＋12 → 31、帰り 12、過ごせる 17。鶴見の坂B：行き 18.5＋13 → 32、帰り 13、過ごせる 15
        assertThat(names(items)).containsExactly("汽車道", "みなとみらい", "大岡川", "鶴見の坂A", "鶴見の坂C", "鶴見の坂B");
        assertThat(items.get(0)).containsEntry("stayMinutes", 37).containsEntry("returnMinutes", 21);
        assertThat(items.get(3)).containsEntry("stayMinutes", 25).containsEntry("outboundMinutes", 27)
            .containsEntry("returnMinutes", 8);
        assertThat(items.get(5)).containsEntry("stayMinutes", 15).containsEntry("outboundMinutes", 32);
    }

    @Test
    void 使える時間が寄り道をしないで着く時間より短ければ時間が足りない() {
        // 桜木町 → 小机：3＋10＋13.5＋5 ＝ 31.5 → 32分
        var reach = okJson("/detour/reach?from=" + SAKURAGICHO + "&t=30&to=" + KOZUKUE);
        assertThat(reach).containsEntry("kind", "not_enough_time").containsEntry("directMinutes", 32)
            .doesNotContainKey("places").doesNotContainKey("bands");
    }

    @Test
    void 徒歩の行き方があれば同じ到達点までの自動の目安と比べて長いほうを使う() {
        var items = items(places(okJson("/detour/reach?from=" + YOKOHAMA + "&t=90")));
        var castle = items.stream()
            .filter(i -> names(List.of(i)).getFirst().equals("小机城址")).findFirst().orElseThrow();
        // 公式の行き方15分（到達点まで）と、同じ到達点までの自動の目安12分 → 15分（行き方の分数なので目安ではない）。
        // 小机まで 13.5＋5 ＝ 18.5、行き 34・帰り 34
        assertThat(castle).containsEntry("stayMinutes", 22).containsEntry("outboundMinutes", 34)
            .containsEntry("access", Map.of("station", Map.of("id", KOZUKUE, "name", "小机駅"),
                "mode", "walk", "minutes", 15, "estimated", false));

        // 自動の目安のほうが長ければ、自動の目安を使い、目安と出す
        jdbc.sql("UPDATE place_access SET minutes = 10").update();
        castle = items(places(okJson("/detour/reach?from=" + YOKOHAMA + "&t=90"))).stream()
            .filter(i -> names(List.of(i)).getFirst().equals("小机城址")).findFirst().orElseThrow();
        assertThat(castle).containsEntry("access", Map.of("station", Map.of("id", KOZUKUE, "name", "小机駅"),
            "mode", "walk", "minutes", 12, "estimated", true));
    }

    @Test
    void 行き方と同じ到達点までの自動の目安の長いほうが上限を超えれば外す() {
        // 公式の行き方10分、同じ到達点までの OSM の道のり18分 → 長いほうの18分が上限の15分を超えるので出さない
        jdbc.sql("UPDATE place_access SET minutes = 10").update();
        jdbc.sql("UPDATE reach.place_walk SET walk_min = 18 WHERE arrival_point_id IS NOT NULL").update();
        assertThat(names(items(places(okJson("/detour/reach?from=" + YOKOHAMA + "&t=90"))))).doesNotContain("小机城址");

        // 同じ到達点までの道のりを計算できない（行が無い）ときだけ、行き方の分数を使う（目安ではない）
        jdbc.sql("DELETE FROM reach.place_walk WHERE arrival_point_id IS NOT NULL").update();
        var castle = items(places(okJson("/detour/reach?from=" + YOKOHAMA + "&t=90"))).stream()
            .filter(i -> names(List.of(i)).getFirst().equals("小机城址")).findFirst().orElseThrow();
        assertThat(castle).containsEntry("access", Map.of("station", Map.of("id", KOZUKUE, "name", "小机駅"),
            "mode", "walk", "minutes", 10, "estimated", false));
    }

    @Test
    void 版を作るときに読んでいない行き方は次の版まで使わない() {
        // 桜木町駅 → 山下公園の徒歩10分の行き方を足す。この版を作るときに読んでいない（reach.build_access に無い）ので、
        // 比べる道のりが版に無く、次の版まで使わない（登録の時刻にかかわらない）
        long accessId = jdbc.sql("""
                INSERT INTO place_access (place_id, station_place_id, mode, minutes, source, verification, created_decision_id)
                SELECT (SELECT id FROM place WHERE public_id = :place), (SELECT id FROM place WHERE public_id = :station),
                       'WALK', 10, 'USER', 'UNVERIFIED', (SELECT created_decision_id FROM place_access LIMIT 1)
                RETURNING id
                """)
            .param("place", sid("place:yamashita")).param("station", SAKURAGICHO).query(Long.class).single();
        // 版より前の時刻で登録されていても使わない
        jdbc.sql("UPDATE place_access SET created_at = '2000-01-01' WHERE id = :id").param("id", accessId).update();
        var yamashita = items(places(okJson("/detour/reach?from=" + SAKURAGICHO + "&t=60"))).stream()
            .filter(i -> names(List.of(i)).getFirst().equals("山下公園")).findFirst().orElseThrow();
        // 山下公園は今までどおり石川町駅からの自動の目安（16分）。桜木町駅からの10分（過ごせる 40分）にはならない
        assertThat(yamashita).containsEntry("stayMinutes", 16);
        @SuppressWarnings("unchecked")
        var access = (Map<String, Object>) yamashita.get("access");
        assertThat(access).containsEntry("station", Map.of("id", sid("place:ishikawacho"), "name", "石川町駅"));

        // 版を作るときに読んだ行き方なら使う（ここでは記録を足して確かめる。比べる道のりが無い＝道がつながらない扱い）
        jdbc.sql("INSERT INTO reach.build_access (build_id, place_access_id) SELECT id, :id FROM reach.build")
            .param("id", accessId).update();
        yamashita = items(places(okJson("/detour/reach?from=" + SAKURAGICHO + "&t=60"))).stream()
            .filter(i -> names(List.of(i)).getFirst().equals("山下公園")).findFirst().orElseThrow();
        assertThat(yamashita).containsEntry("stayMinutes", 40);

        // あとで無効にした行き方は、版に記録があってもすぐに使わない
        jdbc.sql("UPDATE place_access SET status = 'INVALID' WHERE id = :id").param("id", accessId).update();
        yamashita = items(places(okJson("/detour/reach?from=" + SAKURAGICHO + "&t=60"))).stream()
            .filter(i -> names(List.of(i)).getFirst().equals("山下公園")).findFirst().orElseThrow();
        assertThat(yamashita).containsEntry("stayMinutes", 16);
    }

    @Test
    void 版を作ったあとに廃止した駅は降りる駅にしない() {
        // 山下公園はサンプルでは石川町駅からだけ歩ける。石川町駅を廃止すると、グラフは通り抜けるが降りる駅にはしない
        jdbc.sql("UPDATE place SET status = 'ABOLISHED' WHERE public_id = :id").param("id", sid("place:ishikawacho")).update();
        var reach = okJson("/detour/reach?from=" + SAKURAGICHO + "&t=60");
        var items = items(places(reach));
        assertThat(names(items)).containsExactly("汽車道", "みなとみらい", "大岡川");
        assertThat(items).allSatisfy(i -> assertThat(i.get("access").toString()).doesNotContain(sid("place:ishikawacho")));
        // 地図の帯は残る（桜木町駅のまわり）
        assertThat(bandMinimums(reach)).containsExactly(15, 30);
    }

    @Test
    void ACTIVEでない場所は出さない() {
        jdbc.sql("UPDATE place SET status = 'ABOLISHED' WHERE public_id = :id").param("id", sid("place:kishamichi")).update();
        assertThat(names(items(places(okJson("/detour/reach?from=" + SAKURAGICHO + "&t=60")))))
            .containsExactly("みなとみらい", "大岡川", "山下公園");
    }

    private String problemType(String path) {
        return (String) getJson(path).getBody().get("type");
    }

    /** 駅の場所だが、使っている版のグラフに点を持たない駅（取り込んだ範囲の外の駅の代わり）。 */
    private String addStationOutsideBuild() {
        long id = jdbc.sql("""
                INSERT INTO place (public_id, name, spatial_type, geom, origin)
                VALUES ('tststation01', '範囲の外駅', 'POINT', ST_SetSRID(ST_MakePoint(139.632, 35.452), 4326)::geography, 'OPERATOR')
                RETURNING id
                """).query(Long.class).single();
        jdbc.sql("INSERT INTO place_kind (place_id, kind) VALUES (:id, '駅')").param("id", id).update();
        return "tststation01";
    }

    @Test
    void 計算できない理由を種類で返す() {
        assertThat(problemType("/detour/reach?from=" + sid("place:yamashita") + "&t=60"))
            .isEqualTo("urn:ex-day:problem:detour-from-not-station");
        assertThat(problemType("/detour/reach?from=" + SAKURAGICHO + "&t=60&to=" + sid("place:yamashita")))
            .isEqualTo("urn:ex-day:problem:detour-to-not-station");
        assertThat(problemType("/detour/reach?from=" + SAKURAGICHO + "&t=50"))
            .isEqualTo("urn:ex-day:problem:detour-invalid-minutes");
        var fromMissing = getJson("/detour/reach?from=000000000000&t=60");
        assertThat(fromMissing.getStatusCode().value()).isEqualTo(404);
        assertThat(fromMissing.getBody()).containsEntry("type", "urn:ex-day:problem:detour-from-not-found");
        var toMissing = getJson("/detour/reach?from=" + SAKURAGICHO + "&t=60&to=000000000000");
        assertThat(toMissing.getStatusCode().value()).isEqualTo(404);
        assertThat(toMissing.getBody()).containsEntry("type", "urn:ex-day:problem:detour-to-not-found");
        var body = getJson("/detour/reach?from=" + sid("place:yamashita") + "&t=60").getBody();
        assertThat(body).containsEntry("title", "移動を始める駅が正しくない").containsKey("detail");
    }

    @Test
    void 版に入っていない駅は0件に見せず範囲の外として400() {
        String outside = addStationOutsideBuild();
        var from = getJson("/detour/reach?from=" + outside + "&t=60");
        assertThat(from.getStatusCode().value()).isEqualTo(400);
        assertThat(from.getBody()).containsEntry("type", "urn:ex-day:problem:detour-from-out-of-coverage");
        assertThat(problemType("/detour/reach?from=" + SAKURAGICHO + "&t=60&to=" + outside))
            .isEqualTo("urn:ex-day:problem:detour-to-out-of-coverage");
    }

    @Test
    void 版に入っているが鉄道でつながらない到着の駅は400() {
        // サンプルの版に、どの辺ともつながらない点だけを持つ駅を足す
        long place = jdbc.sql("""
                INSERT INTO place (public_id, name, spatial_type, geom, origin)
                VALUES ('tststation03', '離れ駅', 'POINT', ST_SetSRID(ST_MakePoint(139.700, 35.500), 4326)::geography, 'OPERATOR')
                RETURNING id
                """).query(Long.class).single();
        jdbc.sql("INSERT INTO place_kind (place_id, kind) VALUES (:id, '駅')").param("id", place).update();
        long line = jdbc.sql("SELECT id FROM reach.line ORDER BY id LIMIT 1").query(Long.class).single();
        long station = jdbc.sql("""
                INSERT INTO reach.station (place_id, line_id, name, geom)
                VALUES (:place, :line, '離れ', ST_SetSRID(ST_MakePoint(139.700, 35.500), 4326)::geography)
                RETURNING id
                """).param("place", place).param("line", line).query(Long.class).single();
        long build = jdbc.sql("SELECT id FROM reach.build WHERE status = 'ACTIVE'").query(Long.class).single();
        long node = jdbc.sql("""
                INSERT INTO reach.node (build_id, line_id, geom)
                VALUES (:build, :line, ST_SetSRID(ST_MakePoint(139.700, 35.500), 4326)::geography)
                RETURNING id
                """).param("build", build).param("line", line).query(Long.class).single();
        jdbc.sql("INSERT INTO reach.station_node (build_id, station_id, node_id) VALUES (:build, :station, :node)")
            .param("build", build).param("station", station).param("node", node).update();

        var response = getJson("/detour/reach?from=" + SAKURAGICHO + "&t=60&to=tststation03");
        assertThat(response.getStatusCode().value()).isEqualTo(400);
        assertThat(response.getBody()).containsEntry("type", "urn:ex-day:problem:detour-no-rail-route");
    }

    @Test
    void 一つの駅にまとめた駅は寄り道先の駅を主で見せ_歩きは使った駅の場所から測る() {
        // 桜木町と同じ名前の駅の場所（テスト線の駅）を作り、使っている版で桜木町にまとめる（DB V7、#163）。
        // 桜木町の点とは乗換（10分）でつなぎ、山下公園へは、その駅の場所から歩いて4分とする
        long member = jdbc.sql("""
                INSERT INTO place (public_id, name, spatial_type, geom, origin)
                VALUES ('tststation04', '桜木町駅', 'POINT', ST_SetSRID(ST_MakePoint(139.632, 35.452), 4326)::geography, 'OPERATOR')
                RETURNING id
                """).query(Long.class).single();
        jdbc.sql("INSERT INTO place_kind (place_id, kind) VALUES (:id, '駅')").param("id", member).update();
        long line = jdbc.sql("""
                INSERT INTO reach.line (operator, name, service_type, speed_kmh) VALUES ('テスト鉄道', 'テスト線', 'conventional', 40)
                RETURNING id
                """).query(Long.class).single();
        long station = jdbc.sql("""
                INSERT INTO reach.station (place_id, line_id, name, geom)
                SELECT :place, :line, '桜木町', geom FROM place WHERE id = :place RETURNING id
                """).param("place", member).param("line", line).query(Long.class).single();
        long build = jdbc.sql("SELECT id FROM reach.build WHERE status = 'ACTIVE'").query(Long.class).single();
        long node = jdbc.sql("""
                INSERT INTO reach.node (build_id, line_id, geom) SELECT :build, :line, geom FROM place WHERE id = :place RETURNING id
                """).param("build", build).param("line", line).param("place", member).query(Long.class).single();
        jdbc.sql("INSERT INTO reach.station_node (build_id, station_id, node_id) VALUES (:build, :station, :node)")
            .param("build", build).param("station", station).param("node", node).update();
        jdbc.sql("""
                INSERT INTO reach.edge (build_id, kind, source, target, cost, reverse_cost)
                SELECT :build, 'TRANSFER', sn.node_id, :node, 10, 10
                  FROM reach.station_node sn JOIN reach.station s ON s.id = sn.station_id
                 WHERE sn.build_id = :build AND s.place_id = (SELECT id FROM place WHERE public_id = :main)
                """).param("build", build).param("node", node).param("main", SAKURAGICHO).update();
        jdbc.sql("""
                INSERT INTO reach.build_station_group (build_id, place_id, main_place_id)
                SELECT :build, :member, id FROM place WHERE public_id = :main
                """).param("build", build).param("member", member).param("main", SAKURAGICHO).update();
        jdbc.sql("""
                INSERT INTO reach.place_walk (build_id, station_place_id, place_id, walk_min, method)
                SELECT :build, :member, id, 4, 'SAMPLE' FROM place WHERE public_id = :yamashita
                """).param("build", build).param("member", member).param("yamashita", sid("place:yamashita")).update();

        var items = items(places(okJson("/detour/reach?from=" + SAKURAGICHO + "&t=60")));
        @SuppressWarnings("unchecked")
        var yamashita = items.stream()
            .filter(i -> ((Map<String, Object>) i.get("place")).get("name").equals("山下公園")).findFirst().orElseThrow();
        // 寄り道先の駅は主の桜木町で見せ、歩きはテスト線の駅の場所からの4分（石川町からの14分より、乗換10分を足しても短い）
        assertThat(yamashita).containsEntry("access", Map.of("station", Map.of("id", SAKURAGICHO, "name", "桜木町駅"),
            "mode", "walk", "minutes", 4, "estimated", true));
    }

    @Test
    void 続きのページでも駅の範囲の外は400_使っている版がなければ503() {
        String cursor = (String) places(okJson("/detour/reach?from=" + SAKURAGICHO + "&t=60&limit=1")).get("nextCursor");
        assertThat(cursor).isNotNull();
        String outside = addStationOutsideBuild();
        var outOfCoverage = getJson("/detour/reach/places?from=" + SAKURAGICHO + "&t=60&to=" + outside + "&after=" + cursor);
        assertThat(outOfCoverage.getStatusCode().value()).isEqualTo(400);
        assertThat(outOfCoverage.getBody()).containsEntry("type", "urn:ex-day:problem:detour-to-out-of-coverage");

        jdbc.sql("UPDATE reach.build SET status = 'RETIRED' WHERE status = 'ACTIVE'").update();
        var unavailable = getJson("/detour/reach/places?from=" + SAKURAGICHO + "&t=60&after=" + cursor);
        assertThat(unavailable.getStatusCode().value()).isEqualTo(503);
        assertThat(unavailable.getBody()).containsEntry("type", "urn:ex-day:problem:detour-data-unavailable");
    }

    @Test
    void 使っている版がなければ503() {
        jdbc.sql("UPDATE reach.build SET status = 'RETIRED' WHERE status = 'ACTIVE'").update();
        var response = getJson("/detour/reach?from=" + SAKURAGICHO + "&t=60");
        assertThat(response.getStatusCode().value()).isEqualTo(503);
        assertThat(response.getBody()).containsEntry("type", "urn:ex-day:problem:detour-data-unavailable");
    }

    @Test
    void 駅でない_ない場所_時間の形の誤りは400か404() {
        assertThat(getJson("/detour/reach?from=" + sid("place:yamashita") + "&t=60").getStatusCode().value())
            .isEqualTo(400);
        assertThat(getJson("/detour/reach?from=000000000000&t=60").getStatusCode().value()).isEqualTo(404);
        assertThat(getJson("/detour/reach?from=" + SAKURAGICHO + "&t=60&to=" + sid("place:yamashita"))
            .getStatusCode().value()).isEqualTo(400);
        assertThat(getJson("/detour/reach?from=" + SAKURAGICHO + "&t=50").getStatusCode().value()).isEqualTo(400);
        assertThat(getJson("/detour/reach?from=" + SAKURAGICHO + "&t=15").getStatusCode().value()).isEqualTo(400);
        assertThat(getJson("/detour/reach?from=" + SAKURAGICHO + "&t=60&limit=51").getStatusCode().value())
            .isEqualTo(400);
        assertThat(getJson("/detour/reach?from=" + SAKURAGICHO).getStatusCode().value()).isEqualTo(400);
    }
}
