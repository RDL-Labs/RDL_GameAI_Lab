# 予測可能性接続版：10日集計

夜は一日内 11520.0 秒から。出発欄は個人宅を含む拠点半径の退出。中心半径1.25の退出はJSONへ別保存する。

| 日 | 演算・日末処理秒 | 保存秒 | 合計秒 | 拠点退出数 | 荷下ろし回数 | 夜間拠点外tick（全個体） | 夜間距離 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 215.3 | 3.06 | 218.36 | 67 | 14 | 0 | 8.56 |
| 2 | 11.79 | 0.24 | 12.04 | 5 | 4 | 0 | 0.0 |
| 3 | 31.58 | 0.32 | 31.89 | 15 | 4 | 0 | 0.0 |
| 4 | 68.25 | 0.44 | 68.7 | 51 | 5 | 0 | 0.0 |
| 5 | 44.69 | 0.62 | 45.31 | 37 | 3 | 0 | 0.0 |
| 6 | 42.32 | 0.87 | 43.19 | 19 | 3 | 0 | 0.0 |
| 7 | 94.06 | 0.88 | 94.94 | 45 | 4 | 0 | 5.37 |
| 8 | 127.17 | 1.03 | 128.21 | 105 | 6 | 0 | 0.0 |
| 9 | 45.19 | 1.11 | 46.3 | 14 | 5 | 0 | 0.0 |
| 10 | 33.06 | 1.52 | 34.58 | 27 | 2 | 0 | 0.0 |

## 日別・個体別の出発時刻

一日の開始からのシミュレーション秒。実際の拠点境界の退出で、出発候補を考えた時刻とは別。境界の往復も各1回として残す。

| 日 | 個体 | 退出時刻 秒 | 拠点帰還回数 |
| --- | --- | --- | ---: |
| 1 | npc_a | 3474.0, 3578.0, 3586.0, 3639.0, 3658.0, 3669.0, 3683.0, 3705.0, 3752.0, 3758.0, 3766.0, 3790.0, 4044.0 | 13 |
| 1 | npc_b | 3476.0, 3521.0, 3531.0, 3537.0, 3548.0, 3561.0, 3566.0, 3586.0, 3599.0, 3609.0, 3617.0, 3622.0, 3647.0, 3665.0, 3669.0, 3679.0, 3699.0, 3705.0, 3720.0, 3783.0, 3792.0, 10870.0, 10900.0 | 23 |
| 1 | npc_c | 3509.0, 3519.0, 3540.0, 3546.0, 3580.0, 3586.0, 3593.0, 3612.0, 3628.0, 3664.0, 3674.0, 3689.0, 3700.0, 3707.0, 3714.0, 3775.0, 3784.0, 10857.0 | 18 |
| 1 | npc_d | 3478.0, 3495.0, 3507.0, 3579.0, 3590.0, 3612.0, 3673.0, 3680.0, 3700.0, 3708.0, 3737.0, 3771.0, 3841.0 | 13 |
| 2 | npc_a | 21.0 | 1 |
| 2 | npc_b | 49.0 | 1 |
| 2 | npc_c | 845.0, 930.0, 1055.0 | 3 |
| 2 | npc_d | なし | 0 |
| 3 | npc_a | 10.0, 66.0, 255.0, 287.0, 303.0 | 5 |
| 3 | npc_b | 75.0, 354.0, 3717.0, 3752.0 | 4 |
| 3 | npc_c | 38.0, 74.0, 208.0 | 3 |
| 3 | npc_d | 5.0, 685.0, 1021.0 | 3 |
| 4 | npc_a | 315.0, 929.0, 971.0, 1398.0, 5389.0, 6657.0 | 6 |
| 4 | npc_b | 83.0, 120.0, 127.0, 269.0, 323.0 | 5 |
| 4 | npc_c | 53.0, 392.0, 483.0, 2357.0, 2359.0, 2375.0, 2403.0, 2425.0, 2504.0, 2520.0, 2605.0, 2631.0, 2799.0, 2820.0, 2957.0, 2962.0, 3250.0, 3254.0, 3283.0, 3307.0, 3474.0, 3497.0, 3552.0, 3608.0, 3814.0, 3874.0, 3968.0, 3986.0, 4014.0, 4021.0, 4319.0, 4392.0, 4426.0, 4643.0, 4702.0, 6780.0 | 36 |
| 4 | npc_d | 5.0, 1740.0, 4105.0, 4908.0 | 4 |
| 5 | npc_a | 989.0, 1026.0, 1028.0, 1416.0, 1494.0, 1702.0 | 6 |
| 5 | npc_b | 52.0, 78.0, 118.0, 286.0, 387.0, 825.0, 1920.0, 1935.0, 1940.0, 1949.0, 1968.0, 2260.0, 2378.0, 2383.0, 2392.0, 2404.0, 2449.0, 2513.0, 2614.0, 2678.0, 2803.0, 2814.0, 2818.0 | 23 |
| 5 | npc_c | 61.0, 97.0, 138.0, 153.0, 645.0, 694.0, 762.0 | 7 |
| 5 | npc_d | 65.0 | 1 |
| 6 | npc_a | 7.0, 71.0, 94.0, 276.0, 295.0, 486.0, 493.0, 539.0 | 8 |
| 6 | npc_b | 34.0, 82.0 | 2 |
| 6 | npc_c | 84.0, 128.0, 462.0, 551.0, 566.0, 596.0 | 6 |
| 6 | npc_d | 6.0, 2254.0, 2259.0 | 3 |
| 7 | npc_a | 3.0, 70.0, 115.0, 458.0, 480.0, 521.0, 575.0, 674.0 | 8 |
| 7 | npc_b | 53.0, 11450.0 | 2 |
| 7 | npc_c | 75.0, 175.0, 289.0, 330.0, 1287.0, 1305.0, 1485.0, 1607.0, 1632.0, 1722.0, 1796.0, 1851.0, 1869.0, 1943.0, 1951.0, 2385.0, 2425.0, 2442.0, 2494.0, 2532.0, 2575.0, 2625.0, 3360.0 | 23 |
| 7 | npc_d | 5.0, 388.0, 419.0, 1394.0, 1457.0, 1658.0, 1956.0, 2066.0, 4802.0, 5372.0, 5441.0, 5598.0 | 12 |
| 8 | npc_a | 5.0, 30.0, 70.0, 110.0, 1007.0, 1347.0, 1419.0, 1429.0, 1440.0, 1588.0, 1648.0, 1653.0, 1674.0, 1765.0, 1805.0, 1812.0, 1938.0, 1989.0, 2019.0, 2044.0, 2047.0, 2641.0, 2651.0, 2683.0, 2779.0, 2867.0, 2931.0, 3044.0, 3258.0, 3334.0, 3341.0, 3573.0, 3708.0, 6254.0, 6316.0, 6365.0, 6497.0, 6664.0, 6809.0, 6823.0, 6971.0, 7213.0, 7499.0, 7541.0, 7560.0, 7704.0, 7866.0, 7957.0, 7998.0, 8240.0, 8261.0, 8294.0, 8315.0, 8416.0 | 54 |
| 8 | npc_b | 20.0, 78.0, 152.0, 261.0, 292.0, 339.0, 472.0, 627.0, 667.0, 1119.0, 1199.0, 1246.0, 1328.0, 1380.0, 3921.0, 3968.0, 4108.0, 4129.0, 4247.0, 4361.0, 4497.0, 4530.0 | 22 |
| 8 | npc_c | 15.0, 54.0, 79.0, 83.0, 110.0, 1225.0, 1319.0, 1627.0, 1763.0, 1776.0, 3218.0, 3620.0, 3907.0, 3932.0, 4137.0, 4215.0, 4238.0, 4410.0, 4793.0, 5464.0, 6090.0, 7711.0, 7740.0 | 23 |
| 8 | npc_d | 35.0, 425.0, 497.0, 572.0, 713.0, 980.0 | 6 |
| 9 | npc_a | 96.0 | 1 |
| 9 | npc_b | 30.0 | 1 |
| 9 | npc_c | 10.0, 223.0, 384.0, 763.0, 817.0, 3007.0, 3246.0 | 7 |
| 9 | npc_d | 65.0, 87.0, 2752.0, 2893.0, 3833.0 | 5 |
| 10 | npc_a | 61.0, 114.0, 701.0, 1082.0, 1440.0 | 5 |
| 10 | npc_b | 40.0, 80.0, 5235.0 | 3 |
| 10 | npc_c | 83.0, 130.0, 208.0, 252.0, 322.0, 351.0, 403.0, 563.0, 620.0, 722.0 | 10 |
| 10 | npc_d | 124.0, 160.0, 208.0, 249.0, 301.0, 326.0, 425.0, 513.0, 566.0 | 9 |

## 夜間の行動と認知状態

行動欄は通常・集中時の選択行動、認知省略中はsleep/house_idle等のゲート名。認知欄と同じtickを含むため両者を足さない。位置はtick終了時の拠点内外。

| 日 | 個体 | 行動回数 | 認知状態tick | 拠点内 / 外tick | 距離 | 全夜計測 |
| --- | --- | --- | --- | --- | ---: | --- |
| 1 | npc_a | deposit=1, eat=3, process_food=240, refuse=1, request=1, rest=5511, retrieve=3 | normal=5760 | 5760.0 / 0.0 | 0.0 | 一致 |
| 1 | npc_b | eat=2, give=1, process_food=120, request=1, rest=5633, retrieve=3 | normal=5760 | 5760.0 / 0.0 | 0.0 | 一致 |
| 1 | npc_c | rest=1, sleep=5759 | normal=1, sleep=5759 | 5760.0 / 0.0 | 0.0 | 一致 |
| 1 | npc_d | eat=1, process_food=120, rest=2, retrieve=1, scan=6, sleep=5612, walk=18 | focused=118, normal=30, sleep=5612 | 5760.0 / 0.0 | 8.56 | 一致 |
| 2 | npc_a | rest=1, sleep=5759 | normal=1, sleep=5759 | 5760.0 / 0.0 | 0.0 | 一致 |
| 2 | npc_b | rest=1, sleep=5759 | normal=1, sleep=5759 | 5760.0 / 0.0 | 0.0 | 一致 |
| 2 | npc_c | rest=1, sleep=5759 | normal=1, sleep=5759 | 5760.0 / 0.0 | 0.0 | 一致 |
| 2 | npc_d | rest=1, sleep=5759 | normal=1, sleep=5759 | 5760.0 / 0.0 | 0.0 | 一致 |
| 3 | npc_a | rest=1, sleep=5759 | normal=1, sleep=5759 | 5760.0 / 0.0 | 0.0 | 一致 |
| 3 | npc_b | rest=1, sleep=5759 | normal=1, sleep=5759 | 5760.0 / 0.0 | 0.0 | 一致 |
| 3 | npc_c | rest=1, sleep=5759 | normal=1, sleep=5759 | 5760.0 / 0.0 | 0.0 | 一致 |
| 3 | npc_d | rest=1, sleep=5759 | normal=1, sleep=5759 | 5760.0 / 0.0 | 0.0 | 一致 |
| 4 | npc_a | rest=1, sleep=5759 | normal=1, sleep=5759 | 5760.0 / 0.0 | 0.0 | 一致 |
| 4 | npc_b | rest=1, sleep=5759 | normal=1, sleep=5759 | 5760.0 / 0.0 | 0.0 | 一致 |
| 4 | npc_c | rest=1, sleep=5759 | normal=1, sleep=5759 | 5760.0 / 0.0 | 0.0 | 一致 |
| 4 | npc_d | rest=1, sleep=5759 | normal=1, sleep=5759 | 5760.0 / 0.0 | 0.0 | 一致 |
| 5 | npc_a | rest=1, sleep=5759 | normal=1, sleep=5759 | 5760.0 / 0.0 | 0.0 | 一致 |
| 5 | npc_b | rest=1, sleep=5759 | normal=1, sleep=5759 | 5760.0 / 0.0 | 0.0 | 一致 |
| 5 | npc_c | rest=1, sleep=5759 | normal=1, sleep=5759 | 5760.0 / 0.0 | 0.0 | 一致 |
| 5 | npc_d | rest=1, sleep=5759 | normal=1, sleep=5759 | 5760.0 / 0.0 | 0.0 | 一致 |
| 6 | npc_a | rest=1, sleep=5759 | normal=1, sleep=5759 | 5760.0 / 0.0 | 0.0 | 一致 |
| 6 | npc_b | rest=1, sleep=5759 | normal=1, sleep=5759 | 5760.0 / 0.0 | 0.0 | 一致 |
| 6 | npc_c | rest=1, sleep=5759 | normal=1, sleep=5759 | 5760.0 / 0.0 | 0.0 | 一致 |
| 6 | npc_d | rest=1, sleep=5759 | normal=1, sleep=5759 | 5760.0 / 0.0 | 0.0 | 一致 |
| 7 | npc_a | rest=1, sleep=5759 | normal=1, sleep=5759 | 5760.0 / 0.0 | 0.0 | 一致 |
| 7 | npc_b | rest=1, sleep=5748, walk=11 | normal=12, sleep=5748 | 5760.0 / 0.0 | 5.37 | 一致 |
| 7 | npc_c | rest=1, sleep=5759 | normal=1, sleep=5759 | 5760.0 / 0.0 | 0.0 | 一致 |
| 7 | npc_d | rest=1, sleep=5759 | normal=1, sleep=5759 | 5760.0 / 0.0 | 0.0 | 一致 |
| 8 | npc_a | rest=1, sleep=5759 | normal=1, sleep=5759 | 5760.0 / 0.0 | 0.0 | 一致 |
| 8 | npc_b | rest=1, sleep=5759 | normal=1, sleep=5759 | 5760.0 / 0.0 | 0.0 | 一致 |
| 8 | npc_c | rest=1, sleep=5759 | normal=1, sleep=5759 | 5760.0 / 0.0 | 0.0 | 一致 |
| 8 | npc_d | rest=1, sleep=5759 | normal=1, sleep=5759 | 5760.0 / 0.0 | 0.0 | 一致 |
| 9 | npc_a | rest=1, sleep=5759 | normal=1, sleep=5759 | 5760.0 / 0.0 | 0.0 | 一致 |
| 9 | npc_b | rest=1, sleep=5759 | normal=1, sleep=5759 | 5760.0 / 0.0 | 0.0 | 一致 |
| 9 | npc_c | rest=1, sleep=5759 | normal=1, sleep=5759 | 5760.0 / 0.0 | 0.0 | 一致 |
| 9 | npc_d | rest=1, sleep=5759 | normal=1, sleep=5759 | 5760.0 / 0.0 | 0.0 | 一致 |
| 10 | npc_a | rest=1, sleep=5759 | normal=1, sleep=5759 | 5760.0 / 0.0 | 0.0 | 一致 |
| 10 | npc_b | rest=1, sleep=5759 | normal=1, sleep=5759 | 5760.0 / 0.0 | 0.0 | 一致 |
| 10 | npc_c | rest=1, sleep=5759 | normal=1, sleep=5759 | 5760.0 / 0.0 | 0.0 | 一致 |
| 10 | npc_d | rest=1, sleep=5759 | normal=1, sleep=5759 | 5760.0 / 0.0 | 0.0 | 一致 |

## 予測・学習カウンタ

状態の数値項目を名称ごとに記載。恐怖、H、経験件数、選択回数は異なる指標。詳細な試行・予測記録はJSONに保存する。

| 個体 | 保存された数値項目 |
| --- | --- |
| npc_a | continuation_evaluations=269, departures=22, evaluations=61, interruptions=0, learning_updates=22, returns=22, start_evaluations=2 |
| npc_b | continuation_evaluations=151, departures=17, evaluations=47, interruptions=0, learning_updates=17, returns=17, start_evaluations=2 |
| npc_c | continuation_evaluations=247, departures=25, evaluations=75, interruptions=0, learning_updates=25, returns=25, start_evaluations=3 |
| npc_d | continuation_evaluations=255, departures=16, evaluations=94, interruptions=0, learning_updates=16, returns=16, start_evaluations=1 |

日別の増分。予測側のdepartures/returnsは本人の観測で始めた試行・帰還であり、世界側の拠点境界カウンタと同一ではない。

| 日 | 個体 | 当日の予測・学習件数 |
| --- | --- | --- |
| 1 | npc_a | continuation_evaluations=7, departures=1, evaluations=4, interruptions=0, learning_updates=1, returns=1, start_evaluations=1 |
| 1 | npc_b | continuation_evaluations=13, departures=0, evaluations=14, interruptions=0, learning_updates=0, returns=0, start_evaluations=1 |
| 1 | npc_c | continuation_evaluations=9, departures=0, evaluations=12, interruptions=0, learning_updates=0, returns=0, start_evaluations=3 |
| 1 | npc_d | continuation_evaluations=41, departures=1, evaluations=41, interruptions=0, learning_updates=1, returns=1, start_evaluations=1 |
| 2 | npc_a | continuation_evaluations=5, departures=1, evaluations=2, interruptions=0, learning_updates=1, returns=1, start_evaluations=1 |
| 2 | npc_b | continuation_evaluations=5, departures=2, evaluations=3, interruptions=0, learning_updates=2, returns=2, start_evaluations=1 |
| 2 | npc_c | continuation_evaluations=22, departures=3, evaluations=15, interruptions=0, learning_updates=3, returns=3, start_evaluations=0 |
| 2 | npc_d | continuation_evaluations=3, departures=1, evaluations=2, interruptions=0, learning_updates=1, returns=1, start_evaluations=0 |
| 3 | npc_a | continuation_evaluations=8, departures=2, evaluations=2, interruptions=0, learning_updates=2, returns=2, start_evaluations=0 |
| 3 | npc_b | continuation_evaluations=24, departures=2, evaluations=6, interruptions=0, learning_updates=2, returns=2, start_evaluations=0 |
| 3 | npc_c | continuation_evaluations=15, departures=1, evaluations=3, interruptions=0, learning_updates=1, returns=1, start_evaluations=0 |
| 3 | npc_d | continuation_evaluations=4, departures=1, evaluations=3, interruptions=0, learning_updates=1, returns=1, start_evaluations=0 |
| 4 | npc_a | continuation_evaluations=19, departures=2, evaluations=6, interruptions=0, learning_updates=2, returns=2, start_evaluations=0 |
| 4 | npc_b | continuation_evaluations=7, departures=2, evaluations=2, interruptions=0, learning_updates=2, returns=2, start_evaluations=0 |
| 4 | npc_c | continuation_evaluations=58, departures=3, evaluations=3, interruptions=0, learning_updates=3, returns=3, start_evaluations=0 |
| 4 | npc_d | continuation_evaluations=25, departures=1, evaluations=1, interruptions=0, learning_updates=1, returns=1, start_evaluations=0 |
| 5 | npc_a | continuation_evaluations=26, departures=2, evaluations=14, interruptions=0, learning_updates=2, returns=2, start_evaluations=0 |
| 5 | npc_b | continuation_evaluations=44, departures=2, evaluations=6, interruptions=0, learning_updates=2, returns=2, start_evaluations=0 |
| 5 | npc_c | continuation_evaluations=17, departures=2, evaluations=2, interruptions=0, learning_updates=2, returns=2, start_evaluations=0 |
| 5 | npc_d | continuation_evaluations=15, departures=1, evaluations=4, interruptions=0, learning_updates=1, returns=1, start_evaluations=0 |
| 6 | npc_a | continuation_evaluations=32, departures=3, evaluations=3, interruptions=0, learning_updates=3, returns=3, start_evaluations=0 |
| 6 | npc_b | continuation_evaluations=6, departures=1, evaluations=1, interruptions=0, learning_updates=1, returns=1, start_evaluations=0 |
| 6 | npc_c | continuation_evaluations=10, departures=1, evaluations=4, interruptions=0, learning_updates=1, returns=1, start_evaluations=0 |
| 6 | npc_d | continuation_evaluations=39, departures=1, evaluations=1, interruptions=0, learning_updates=1, returns=1, start_evaluations=0 |
| 7 | npc_a | continuation_evaluations=26, departures=3, evaluations=4, interruptions=0, learning_updates=3, returns=3, start_evaluations=0 |
| 7 | npc_b | continuation_evaluations=12, departures=2, evaluations=6, interruptions=0, learning_updates=2, returns=2, start_evaluations=0 |
| 7 | npc_c | continuation_evaluations=39, departures=7, evaluations=8, interruptions=0, learning_updates=7, returns=7, start_evaluations=0 |
| 7 | npc_d | continuation_evaluations=63, departures=4, evaluations=7, interruptions=0, learning_updates=4, returns=4, start_evaluations=0 |
| 8 | npc_a | continuation_evaluations=108, departures=4, evaluations=17, interruptions=0, learning_updates=4, returns=4, start_evaluations=0 |
| 8 | npc_b | continuation_evaluations=32, departures=3, evaluations=4, interruptions=0, learning_updates=3, returns=3, start_evaluations=0 |
| 8 | npc_c | continuation_evaluations=38, departures=4, evaluations=21, interruptions=0, learning_updates=4, returns=4, start_evaluations=0 |
| 8 | npc_d | continuation_evaluations=10, departures=2, evaluations=3, interruptions=0, learning_updates=2, returns=2, start_evaluations=0 |
| 9 | npc_a | continuation_evaluations=14, departures=2, evaluations=2, interruptions=0, learning_updates=2, returns=2, start_evaluations=0 |
| 9 | npc_b | continuation_evaluations=4, departures=1, evaluations=3, interruptions=0, learning_updates=1, returns=1, start_evaluations=0 |
| 9 | npc_c | continuation_evaluations=31, departures=3, evaluations=3, interruptions=0, learning_updates=3, returns=3, start_evaluations=0 |
| 9 | npc_d | continuation_evaluations=39, departures=3, evaluations=25, interruptions=0, learning_updates=3, returns=3, start_evaluations=0 |
| 10 | npc_a | continuation_evaluations=24, departures=2, evaluations=7, interruptions=0, learning_updates=2, returns=2, start_evaluations=0 |
| 10 | npc_b | continuation_evaluations=4, departures=2, evaluations=2, interruptions=0, learning_updates=2, returns=2, start_evaluations=0 |
| 10 | npc_c | continuation_evaluations=8, departures=1, evaluations=4, interruptions=0, learning_updates=1, returns=1, start_evaluations=0 |
| 10 | npc_d | continuation_evaluations=16, departures=1, evaluations=7, interruptions=0, learning_updates=1, returns=1, start_evaluations=0 |

## 計測範囲

run_integrated：848.2秒、累積割当 122.3 GB、GC 23.32秒。
コンパイルと日次保存を含み、最終JSON書き出しを除く。累積割当は同時使用量ではない。

日別・個体別の時刻、実行行動、身体、夜間ゲートと学習記録は report.json。
通常生活の単発試験で、旧実行との時間差を新機能だけの費用や改善率とはしない。
