-- tools/reach/tests/station_group_case_single.sql：同じ名前の駅の場所が1つしかない T1 をまとめようとすると失敗する
INSERT INTO svc_station_group VALUES (1, 'T1');
