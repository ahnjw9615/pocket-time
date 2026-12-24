part of 'game.dart';

// First badge battles. Trainer records and sources are listed in docs/GYMS.md.
// Trainer AI hints are local to Pocket Time. Preserve move and party order.
// dart format off
const gyms = <Gym>[
  // FireRed and LeafGreen
  Gym(0, '웅', '회색', '바위', '회색', '롱스톤의 암석봉인은 스피드를 낮춰.', [
    Rival(74, 12, [33, 111]),
    Rival(95, 14, [33, 106, 20, 317], opening: 317),
  ]),
  Gym(1, '이슬', '블루', '물', '블루', '물의파동으로 혼란을 노리고 HP를 회복해.', [
    Rival(120, 18, [33, 106, 105, 352], opening: 352, ability: 1),
    Rival(121, 21, [229, 129, 105, 352], ability: 1),
  ]),
  Gym(2, '마티스', '오렌지', '전기', '갈색', '마비와 반드시 맞는 전격파를 조심해.', [
    Rival(100, 21, [351, 33, 103, 49], opening: 351),
    Rival(25, 18, [351, 86, 98, 104], opening: 86),
    Rival(26, 24, [351, 86, 98, 104], opening: 86),
  ]),
  Gym(3, '민화', '무지개', '풀', '무지개', '가루 기술을 뿌리고 기가드레인으로 회복해.', [
    Rival(71, 29, [78, 51, 77, 202], opening: 78, female: true),
    Rival(114, 24, [77, 132, 275, 202], opening: 77, female: true),
    Rival(45, 29, [79, 51, 78, 202], opening: 79, female: true),
  ]),
  Gym(4, '독수', '핑크', '독', '연분홍', '맹독으로 시간을 끌고 자폭도 노려.', [
    Rival(109, 37, [120, 124, 108, 92], opening: 92),
    Rival(89, 39, [107, 124, 151, 92], opening: 107, ability: 1),
    Rival(109, 37, [120, 124, 108, 92], opening: 92),
    Rival(110, 43, [33, 124, 108, 92], opening: 92),
  ]),
  Gym(5, '초련', '골드', '에스퍼', '노랑', '장벽을 세우고 명상으로 특공을 높여.', [
    Rival(64, 38, [60, 115, 248, 347], opening: 115),
    Rival(122, 37, [112, 60, 226, 347], opening: 112, female: true),
    Rival(49, 38, [60, 16, 141, 48], opening: 48, female: true),
    Rival(65, 43, [94, 105, 248, 347], opening: 347),
  ]),
  Gym(6, '강연', '진홍색', '불꽃', '홍련', '회오리불꽃으로 발을 묶고 불대문자를 써.', [
    Rival(58, 42, [44, 46, 36, 126], opening: 126),
    Rival(77, 40, [23, 340, 83, 126], opening: 83, ability: 1),
    Rival(78, 42, [23, 340, 83, 126], opening: 83, ability: 1),
    Rival(59, 47, [44, 46, 36, 126], opening: 126),
  ]),
  Gym(7, '비주기', '그린', '땅', '상록', '전원이 지진을 배웠어. 비행 타입을 활용해.', [
    Rival(111, 45, [36, 350, 184, 89], opening: 184),
    Rival(51, 42, [163, 328, 189, 89]),
    Rival(31, 44, [24, 89, 40, 34], female: true),
    Rival(34, 45, [24, 89, 40, 37]),
    Rival(111, 50, [36, 350, 184, 89]),
  ]),
  // HeartGold and SoulSilver
  Gym(8, '비상', '윙', '비행', '도라지', '모래뿌리기로 명중을 낮추고 날개쉬기로 버텨.', [
    Rival(16, 9, [33, 28], opening: 28),
    Rival(17, 13, [33, 355, 16]),
  ]),
  Gym(9, '호일', '인섹트', '벌레', '고동', '스라크는 유턴으로 공격하면서 교체해.', [
    Rival(123, 17, [369, 98, 43, 116], opening: 369, ability: 1, female: true, item: GymItem.sitrus),
    Rival(11, 15, [33], female: true),
    Rival(14, 15, [40], female: true),
  ]),
  Gym(10, '꼭두', '레귤러', '노말', '금빛', '헤롱헤롱과 위력이 오르는 구르기를 조심해.', [
    Rival(35, 17, [102, 227, 3, 118], opening: 118, female: true),
    Rival(241, 19, [23, 205, 213, 208], opening: 213, ability: 1, female: true, item: GymItem.lum),
  ]),
  Gym(11, '유빈', '팬텀', '고스트', '인주', '잠재운 뒤 꿈먹기와 악몽을 노려.', [
    Rival(92, 21, [122, 180, 212, 174], opening: 212),
    Rival(93, 21, [95, 138, 174, 171], opening: 95),
    Rival(94, 25, [95, 247, 212, 389], opening: 95, item: GymItem.sitrus),
    Rival(93, 23, [174, 212, 389, 101], opening: 174),
  ]),
  Gym(12, '사도', '쇼크', '격투', '진청', '힘껏펀치를 준비하면 먼저 공격해.', [
    Rival(57, 29, [43, 104, 157, 264], opening: 104),
    Rival(62, 31, [95, 34, 57, 264], opening: 95, item: GymItem.sitrus),
  ]),
  Gym(13, '규리', '스틸', '강철', '담청', '코일 두 마리가 전기자석파로 마비를 걸어.', [
    Rival(81, 30, [85, 49, 48, 86], opening: 86),
    Rival(81, 30, [85, 49, 48, 86], opening: 86),
    Rival(208, 35, [231, 88, 201, 103], opening: 201, ability: 1, female: true, item: GymItem.sitrus),
  ]),
  Gym(14, '류옹', '아이스', '얼음', '황토', '싸라기눈 속에서 잠자기와 잠꼬대를 써.', [
    Rival(86, 30, [196, 156, 173, 258], opening: 258),
    Rival(87, 32, [62, 156, 214, 420]),
    Rival(221, 34, [59, 423, 426, 258], ability: 1, item: GymItem.sitrus),
  ]),
  Gym(15, '이향', '라이징', '드래곤', '검은먹', '용의분노는 HP를 40씩 깎아.', [
    Rival(130, 38, [44, 239, 82, 406], opening: 82, female: true),
    Rival(148, 38, [86, 21, 401, 406], opening: 86, female: true),
    Rival(148, 38, [86, 21, 126, 406], opening: 86, female: true),
    Rival(230, 41, [56, 108, 63, 406], ability: 1, female: true, item: GymItem.sitrus),
  ]),
  // Emerald
  Gym(16, '원규', '스톤', '바위', '금탄', '꼬마돌 두 마리 뒤에 코코파스가 나와.', [
    Rival(74, 12, [33, 111, 88, 317], opening: 111, female: true),
    Rival(74, 12, [33, 111, 88, 317], opening: 88, female: true),
    Rival(299, 15, [335, 106, 33, 317], opening: 335, female: true, item: GymItem.oran),
  ]),
  Gym(17, '철구', '너클', '격투', '무로', '벌크업으로 공격과 방어를 함께 높여.', [
    Rival(66, 16, [2, 67, 69, 339], opening: 339),
    Rival(307, 16, [264, 113, 115, 339], opening: 113),
    Rival(296, 19, [292, 233, 179, 339], opening: 339, item: GymItem.sitrus),
  ]),
  Gym(18, '암페어', '다이나모', '전기', '보라', '전격파와 마비에 대비해. 찌리리공은 자폭도 해.', [
    Rival(100, 20, [205, 209, 120, 351], opening: 209),
    Rival(309, 20, [351, 43, 98, 336], opening: 351),
    Rival(82, 22, [48, 351, 86, 49], opening: 86),
    Rival(310, 24, [98, 86, 351, 336], opening: 86, item: GymItem.sitrus),
  ]),
  Gym(19, '민지', '히트', '불꽃', '용암', '쾌청으로 강화한 오버히트를 조심해.', [
    Rival(322, 24, [315, 36, 222, 241], opening: 241, female: true),
    Rival(218, 24, [315, 123, 113, 241], opening: 113, female: true),
    Rival(323, 26, [315, 33, 241, 213], opening: 241, female: true),
    Rival(324, 29, [315, 241, 34, 213], opening: 315, female: true, item: GymItem.herb),
  ]),
  Gym(20, '종길', '밸런스', '노말', '등화', '상태 이상에 걸리면 객기의 위력이 두 배야.', [
    Rival(327, 27, [298, 60, 263, 227], opening: 298),
    Rival(288, 27, [163, 263, 227, 185], opening: 227),
    Rival(264, 29, [163, 187, 263, 29], opening: 187),
    Rival(289, 31, [68, 281, 263, 185], opening: 281, item: GymItem.sitrus),
  ]),
  Gym(21, '은송', '깃털', '비행', '검방울', '제비반환은 빗나가지 않아. 파비코리는 지진도 써.', [
    Rival(333, 29, [195, 119, 219, 332], opening: 219, female: true),
    Rival(357, 29, [241, 332, 76, 235], opening: 241, female: true),
    Rival(279, 30, [55, 48, 182, 332], opening: 48, female: true),
    Rival(227, 31, [28, 31, 211, 332], opening: 28, female: true),
    Rival(334, 33, [89, 225, 349, 332], opening: 349, female: true, item: GymItem.oran),
  ]),
  Gym(22, '풍&란', '마인드', '에스퍼', '이끼', '쾌청을 깔고 솔라빔과 화염방사를 써.', [
    Rival(344, 41, [89, 246, 94, 113], opening: 113),
    Rival(178, 41, [94, 241, 109, 347], opening: 347),
    Rival(337, 42, [113, 94, 95, 347], opening: 95, item: GymItem.sitrus),
    Rival(338, 42, [241, 76, 94, 53], opening: 241, item: GymItem.sitrus),
  ]),
  Gym(23, '아단', '레인', '물', '루네', '킹드라는 잠자기로 회복하고 바로 깨어나.', [
    Rival(370, 41, [352, 213, 186, 175], opening: 186, female: true),
    Rival(340, 41, [240, 352, 133, 89], opening: 240),
    Rival(364, 43, [227, 34, 62, 352], opening: 34),
    Rival(342, 43, [352, 152, 269, 43], opening: 269),
    Rival(230, 46, [352, 104, 58, 156], opening: 104, item: GymItem.chesto),
  ]),
  // Platinum
  Gym(24, '강석', '콜', '바위', '무쇠', '스텔스록이 깔리면 교체할 때 피해를 받아.', [
    Rival(74, 12, [88, 446], opening: 446),
    Rival(95, 12, [88, 103, 446]),
    Rival(408, 14, [29, 228, 43]),
  ]),
  Gym(25, '유채', '포리스트', '풀', '영원', '무거운 친구일수록 풀묶기에 큰 피해를 받아.', [
    Rival(387, 20, [447, 75, 241, 115], opening: 115),
    Rival(421, 20, [447, 345, 73, 219], opening: 73, female: true),
    Rival(407, 22, [447, 345, 40, 78], opening: 78, female: true, item: GymItem.sitrus),
  ]),
  Gym(26, '멜리사', '레릭', '고스트', '연고', '화상과 혼란을 걸고 섀도볼을 노려.', [
    Rival(355, 24, [261, 248, 425, 228], opening: 261, female: true),
    Rival(93, 24, [421, 389, 109, 95], opening: 95, female: true),
    Rival(429, 26, [247, 60, 345, 109], opening: 109, female: true, item: GymItem.sitrus),
  ]),
  Gym(27, '자두', '코블', '격투', '장막', '드레인펀치로 피해를 주면서 HP도 채워.', [
    Rival(307, 28, [409, 93, 252, 317], opening: 252, female: true),
    Rival(67, 29, [2, 70, 116, 317], opening: 116),
    Rival(448, 32, [409, 232, 198, 395], opening: 395),
  ]),
  Gym(28, '맥실러', '펜', '물', '들판', 'HP가 절반 이하면 소금물의 위력이 두 배야.', [
    Rival(130, 33, [362, 127, 44, 239], opening: 239),
    Rival(195, 34, [352, 341, 317, 281], opening: 281),
    Rival(419, 37, [362, 242, 423, 453], opening: 453, item: GymItem.sitrus),
  ]),
  Gym(29, '동관', '마인', '강철', '운하', '바리톱스는 받은 피해를 메탈버스트로 돌려줘.', [
    Rival(82, 37, [430, 85, 161, 319], opening: 319),
    Rival(208, 38, [430, 89, 423, 201], opening: 201),
    Rival(411, 41, [368, 444, 334, 269], opening: 334, item: GymItem.sitrus),
  ]),
  Gym(30, '무청', '글레이셔', '얼음', '선단', '싸라기눈 속에서는 눈보라가 빗나가지 않아.', [
    Rival(215, 40, [185, 420, 163, 332], opening: 420, ability: 1, female: true),
    Rival(221, 40, [258, 89, 444, 419], opening: 258, female: true),
    Rival(460, 42, [452, 411, 352, 419], opening: 452, female: true),
    Rival(478, 44, [247, 104, 94, 59], opening: 104, female: true, item: GymItem.sitrus),
  ]),
  Gym(31, '전진', '비컨', '전기', '물가', '전기 기술에 강한 땅도 얼음엄니를 조심해.', [
    Rival(135, 46, [451, 86, 231, 98], opening: 86),
    Rival(26, 46, [451, 324, 411, 98], opening: 451),
    Rival(405, 48, [422, 423, 424, 242], opening: 422),
    Rival(466, 50, [9, 7, 416, 98], opening: 9, item: GymItem.sitrus),
  ]),
];
// dart format on
