-- tools/reach/tests/station_group_case_notfound.sql：書いた路線で駅の場所が決まらないと失敗する（K線に T1 の駅はない）
INSERT INTO svc_station_group VALUES (1, 'T1');
INSERT INTO svc_station_group_place VALUES (1, 1, 'テスト鉄道', 'A線'), (1, 2, 'テスト鉄道', 'K線');
