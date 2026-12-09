extends RefCounted
## PRTS 初始立绘，限私测。矩形按原图左、上、右、下记录（右下不含）。
## 负的上边界为原画顶端紧贴耳尖或发冠时补入的透明留白。focus_px 为原图上的脸、双肩、腰线实色采样点。
const ENTRIES := {
	"melan": {
		"name": "玫兰莎",
		"original_file": "立绘_玫兰莎_1.png",
		"operator_page": "https://prts.wiki/w/%E7%8E%AB%E5%85%B0%E8%8E%8E",
		"file_page": "https://prts.wiki/w/%E6%96%87%E4%BB%B6:%E7%AB%8B%E7%BB%98_%E7%8E%AB%E5%85%B0%E8%8E%8E_1.png",
		"download": "https://media.prts.wiki/0/09/%E7%AB%8B%E7%BB%98_%E7%8E%AB%E5%85%B0%E8%8E%8E_1.png",
		"source": ".local_portraits/melan.png",
		"prts_sha1": "223050a1d67dcc9148c3bc3a2271f62705c3cb54",
		"source_sha256": "8ca4e62663df41e355ff74964123dd27c858790e6cf4dc790deb1d069f5198e4",
		"size_px": [
			1024,
			1024
		],
		"crop_ltrb": [
			41,
			0,
			852,
			418
		],
		"private_path": "res://Assets/Presentation/SAbilityTest/Kill/melan.png",
		"pixel_sha256": "b1c1960b68fff0b850edabfc9c533421ee183c819f73c7530d29ea9e7daef729",
		"head_ltrb": [
			373,
			16,
			549,
			213
		],
		"focus_px": {
			"face": [
				451,
				152
			],
			"left_shoulder": [
				397,
				238
			],
			"right_shoulder": [
				500,
				242
			],
			"waist": [
				455,
				406
			]
		}
	},
	"kroos": {
		"name": "克洛丝",
		"original_file": "立绘_克洛丝_1.png",
		"operator_page": "https://prts.wiki/w/%E5%85%8B%E6%B4%9B%E4%B8%9D",
		"file_page": "https://prts.wiki/w/%E6%96%87%E4%BB%B6:%E7%AB%8B%E7%BB%98_%E5%85%8B%E6%B4%9B%E4%B8%9D_1.png",
		"download": "https://media.prts.wiki/b/ba/%E7%AB%8B%E7%BB%98_%E5%85%8B%E6%B4%9B%E4%B8%9D_1.png",
		"source": ".local_portraits/kroos.png",
		"prts_sha1": "2337862bf1c3a912cd79f0aa44111e60e69c5cfc",
		"source_sha256": "d2fb67442bc197dcee6fec6126e3d9f24d062f55b4990e9847f019649fbbe396",
		"size_px": [
			1024,
			1024
		],
		"crop_ltrb": [
			38,
			-4,
			912,
			446
		],
		"private_path": "res://Assets/Presentation/SAbilityTest/Kill/kroos.png",
		"pixel_sha256": "573ba7df8afefe7e9a65fae1b1064470c3b663c38033bac8b603820469ce68a4",
		"head_ltrb": [
			389,
			12,
			578,
			221
		],
		"focus_px": {
			"face": [
				471,
				168
			],
			"left_shoulder": [
				393,
				242
			],
			"right_shoulder": [
				545,
				246
			],
			"waist": [
				426,
				434
			]
		}
	},
	"fang": {
		"name": "芬",
		"original_file": "立绘_芬_1.png",
		"operator_page": "https://prts.wiki/w/%E8%8A%AC",
		"file_page": "https://prts.wiki/w/%E6%96%87%E4%BB%B6:%E7%AB%8B%E7%BB%98_%E8%8A%AC_1.png",
		"download": "https://media.prts.wiki/a/af/%E7%AB%8B%E7%BB%98_%E8%8A%AC_1.png",
		"source": ".local_portraits/fang.png",
		"prts_sha1": "ee5dd7285775a4317b435bb6e932242a6a3c0d16",
		"source_sha256": "0abe1b98508b83b3460490781e20bdcfd83301ecf40df3316538ee29be538a03",
		"size_px": [
			1024,
			1024
		],
		"crop_ltrb": [
			110,
			37,
			873,
			430
		],
		"private_path": "res://Assets/Presentation/SAbilityTest/Kill/fang.png",
		"pixel_sha256": "b0890a6e75459be6caabf568979705d45f7a8def9ace25951cb633d3681a6b1a",
		"head_ltrb": [
			406,
			57,
			557,
			217
		],
		"focus_px": {
			"face": [
				487,
				180
			],
			"left_shoulder": [
				434,
				250
			],
			"right_shoulder": [
				557,
				250
			],
			"waist": [
				463,
				418
			]
		}
	},
	"hibisc": {
		"name": "芙蓉",
		"original_file": "立绘_芙蓉_1.png",
		"operator_page": "https://prts.wiki/w/%E8%8A%99%E8%93%89",
		"file_page": "https://prts.wiki/w/%E6%96%87%E4%BB%B6:%E7%AB%8B%E7%BB%98_%E8%8A%99%E8%93%89_1.png",
		"download": "https://media.prts.wiki/b/b9/%E7%AB%8B%E7%BB%98_%E8%8A%99%E8%93%89_1.png",
		"source": ".local_portraits/hibisc.png",
		"prts_sha1": "17aae39446cdfc25b94c413706b12dbe1b83d020",
		"source_sha256": "7f922d390e6c480722d5411001be5d9e48645561ddff9c7fbe4d7061c4d8f2d7",
		"size_px": [
			1024,
			1024
		],
		"crop_ltrb": [
			123,
			20,
			909,
			426
		],
		"private_path": "res://Assets/Presentation/SAbilityTest/Kill/hibisc.png",
		"pixel_sha256": "b0c153a3cbf0a7ad098c3543fdc875dfc546ddce9ff217f31ebbc76bca0965a7",
		"head_ltrb": [
			414,
			41,
			582,
			221
		],
		"focus_px": {
			"face": [
				516,
				164
			],
			"left_shoulder": [
				426,
				246
			],
			"right_shoulder": [
				594,
				246
			],
			"waist": [
				496,
				414
			]
		}
	},
	"rope": {
		"name": "暗索",
		"original_file": "立绘_暗索_1.png",
		"operator_page": "https://prts.wiki/w/%E6%9A%97%E7%B4%A2",
		"file_page": "https://prts.wiki/w/%E6%96%87%E4%BB%B6:%E7%AB%8B%E7%BB%98_%E6%9A%97%E7%B4%A2_1.png",
		"download": "https://media.prts.wiki/0/00/%E7%AB%8B%E7%BB%98_%E6%9A%97%E7%B4%A2_1.png",
		"source": ".local_portraits/rope.png",
		"prts_sha1": "ece71a610052726940266e61df9e31b457f01a8f",
		"source_sha256": "6bb709d71cf6a2a8c591b287bf679201acc98d91b67b39a951ffe011db5f8b46",
		"size_px": [
			1024,
			1024
		],
		"crop_ltrb": [
			67,
			-4,
			949,
			451
		],
		"private_path": "res://Assets/Presentation/SAbilityTest/Kill/rope.png",
		"pixel_sha256": "9c83f904dc167949f9d56bb76c2a5df790c31531e31e0e022b82f3c5f9e3cb54",
		"head_ltrb": [
			344,
			12,
			594,
			242
		],
		"focus_px": {
			"face": [
				524,
				188
			],
			"left_shoulder": [
				463,
				287
			],
			"right_shoulder": [
				586,
				287
			],
			"waist": [
				512,
				438
			]
		}
	},
	"glaze": {
		"name": "安比尔",
		"original_file": "立绘_安比尔_1.png",
		"operator_page": "https://prts.wiki/w/%E5%AE%89%E6%AF%94%E5%B0%94",
		"file_page": "https://prts.wiki/w/%E6%96%87%E4%BB%B6:%E7%AB%8B%E7%BB%98_%E5%AE%89%E6%AF%94%E5%B0%94_1.png",
		"download": "https://media.prts.wiki/3/3e/%E7%AB%8B%E7%BB%98_%E5%AE%89%E6%AF%94%E5%B0%94_1.png",
		"source": ".local_portraits/glaze.png",
		"prts_sha1": "0214534f03fbb1e45acabd0547a89b9fa05a7de5",
		"source_sha256": "ffa994e38b4ee769b6b1c85d82fa40b2b9cb68e28ab2f5dd274bddf010ba83ee",
		"size_px": [
			1024,
			1024
		],
		"crop_ltrb": [
			95,
			0,
			913,
			422
		],
		"private_path": "res://Assets/Presentation/SAbilityTest/Kill/glaze.png",
		"pixel_sha256": "43d79afdd527a46d54b0c4486b175da0aa32c71dac5c0d1a908446c827141cac",
		"head_ltrb": [
			430,
			12,
			606,
			221
		],
		"focus_px": {
			"face": [
				504,
				164
			],
			"left_shoulder": [
				442,
				242
			],
			"right_shoulder": [
				569,
				242
			],
			"waist": [
				496,
				410
			]
		}
	},
	"greyy": {
		"name": "格雷伊",
		"original_file": "立绘_格雷伊_1.png",
		"operator_page": "https://prts.wiki/w/%E6%A0%BC%E9%9B%B7%E4%BC%8A",
		"file_page": "https://prts.wiki/w/%E6%96%87%E4%BB%B6:%E7%AB%8B%E7%BB%98_%E6%A0%BC%E9%9B%B7%E4%BC%8A_1.png",
		"download": "https://media.prts.wiki/9/93/%E7%AB%8B%E7%BB%98_%E6%A0%BC%E9%9B%B7%E4%BC%8A_1.png",
		"source": ".local_portraits/greyy.png",
		"prts_sha1": "9caa6cadb10758f8c84bdb167e43951d41f8da40",
		"source_sha256": "ea317283cb919c40af5093fdf423102bbaedabef564a559a992ebfaa58324a40",
		"size_px": [
			1024,
			1024
		],
		"crop_ltrb": [
			10,
			-8,
			900,
			451
		],
		"private_path": "res://Assets/Presentation/SAbilityTest/Kill/greyy.png",
		"pixel_sha256": "abf0d57b36c26dd20bb8d7578b229d538202b34a4dfead8979c88e87ab75e56e",
		"head_ltrb": [
			360,
			8,
			537,
			205
		],
		"focus_px": {
			"face": [
				451,
				147
			],
			"left_shoulder": [
				401,
				233
			],
			"right_shoulder": [
				545,
				242
			],
			"waist": [
				475,
				438
			]
		}
	},
	"snakek": {
		"name": "蛇屠箱",
		"original_file": "立绘_蛇屠箱_1.png",
		"operator_page": "https://prts.wiki/w/%E8%9B%87%E5%B1%A0%E7%AE%B1",
		"file_page": "https://prts.wiki/w/%E6%96%87%E4%BB%B6:%E7%AB%8B%E7%BB%98_%E8%9B%87%E5%B1%A0%E7%AE%B1_1.png",
		"download": "https://media.prts.wiki/c/c7/%E7%AB%8B%E7%BB%98_%E8%9B%87%E5%B1%A0%E7%AE%B1_1.png",
		"source": ".local_portraits/snakek.png",
		"prts_sha1": "3f72aaca3d7b2cde6cfc4abb6015555615a37974",
		"source_sha256": "fd4ed031e07e684c5c79d47a20f37c01b8007f47fde70c2abe4688776d1dad60",
		"size_px": [
			1024,
			1024
		],
		"crop_ltrb": [
			125,
			8,
			1024,
			487
		],
		"private_path": "res://Assets/Presentation/SAbilityTest/Kill/snakek.png",
		"pixel_sha256": "b94aaf7101e605bb99dc7f9978a6f090496003cd6efe3acbc769d104a429e879",
		"head_ltrb": [
			504,
			25,
			713,
			225
		],
		"focus_px": {
			"face": [
				594,
				176
			],
			"left_shoulder": [
				537,
				254
			],
			"right_shoulder": [
				680,
				250
			],
			"waist": [
				532,
				475
			]
		}
	},
	"chen": {
		"name": "陈",
		"original_file": "立绘_陈_1.png",
		"operator_page": "https://prts.wiki/w/%E9%99%88",
		"file_page": "https://prts.wiki/w/%E6%96%87%E4%BB%B6:%E7%AB%8B%E7%BB%98_%E9%99%88_1.png",
		"download": "https://media.prts.wiki/b/bc/%E7%AB%8B%E7%BB%98_%E9%99%88_1.png",
		"source": ".local_portraits/chen.png",
		"prts_sha1": "6b14ae84a641c7bec76bfea4df37b1561984118c",
		"source_sha256": "37a5d9fab437c72f2d11164ae68b3e6637f25d5187e6c841e976663eb9a3bda8",
		"size_px": [
			1024,
			1024
		],
		"crop_ltrb": [
			103,
			0,
			913,
			418
		],
		"private_path": "res://Assets/Presentation/SAbilityTest/Kill/chen.png",
		"pixel_sha256": "d38cd5fc6d29d41e15b11001f098bb199d6b5909173e45f9dec8fa5d558998b8",
		"head_ltrb": [
			442,
			16,
			590,
			217
		],
		"focus_px": {
			"face": [
				512,
				164
			],
			"left_shoulder": [
				475,
				250
			],
			"right_shoulder": [
				606,
				250
			],
			"waist": [
				500,
				406
			]
		}
	},
	"kaleido": {
		"name": "镜匠",
		"original_file": "立绘_镜匠_1.png",
		"operator_page": "https://prts.wiki/w/%E9%95%9C%E5%8C%A0",
		"file_page": "https://prts.wiki/w/%E6%96%87%E4%BB%B6:%E7%AB%8B%E7%BB%98_%E9%95%9C%E5%8C%A0_1.png",
		"download": "https://media.prts.wiki/3/3f/%E7%AB%8B%E7%BB%98_%E9%95%9C%E5%8C%A0_1.png",
		"source": ".local_portraits/kaleido.png",
		"prts_sha1": "f1e0c06dd793116d470d340810c29bdfbf0c3474",
		"source_sha256": "624aee872f7469f554a2a0017305385b9064428adacc9f8e1367d1004ee95076",
		"size_px": [
			1380,
			1380
		],
		"crop_ltrb": [
			84,
			-22,
			1219,
			563
		],
		"private_path": "res://Assets/Presentation/SAbilityTest/Kill/kaleido.png",
		"pixel_sha256": "04e2da86f61e087a9acdf618f7d3f4bd615453bea94b4d58f2ad315697465978",
		"head_ltrb": [
			546,
			0,
			756,
			282
		],
		"focus_px": {
			"face": [
				651,
				193
			],
			"left_shoulder": [
				580,
				320
			],
			"right_shoulder": [
				740,
				337
			],
			"waist": [
				651,
				546
			]
		}
	},
	"folivo": {
		"name": "稀音",
		"original_file": "立绘_稀音_1.png",
		"operator_page": "https://prts.wiki/w/%E7%A8%80%E9%9F%B3",
		"file_page": "https://prts.wiki/w/%E6%96%87%E4%BB%B6:%E7%AB%8B%E7%BB%98_%E7%A8%80%E9%9F%B3_1.png",
		"download": "https://media.prts.wiki/d/dd/%E7%AB%8B%E7%BB%98_%E7%A8%80%E9%9F%B3_1.png",
		"source": ".local_portraits/folivo.png",
		"prts_sha1": "268e72d385c710a6caf12d6b4762b757dbf6449a",
		"source_sha256": "27f2e05438945ddbf794cc4658574db8de08ec78b49fab0a103fd26e742b7f62",
		"size_px": [
			1024,
			1024
		],
		"crop_ltrb": [
			50,
			0,
			868,
			422
		],
		"private_path": "res://Assets/Presentation/SAbilityTest/Kill/folivo.png",
		"pixel_sha256": "fc483eb8406d6954428e396883746775dd02e2908520df033d897cbc442d672f",
		"head_ltrb": [
			393,
			16,
			590,
			201
		],
		"focus_px": {
			"face": [
				463,
				143
			],
			"left_shoulder": [
				418,
				242
			],
			"right_shoulder": [
				561,
				250
			],
			"waist": [
				463,
				410
			]
		}
	},
	"makiri": {
		"name": "松桐",
		"original_file": "立绘_松桐_1.png",
		"operator_page": "https://prts.wiki/w/%E6%9D%BE%E6%A1%90",
		"file_page": "https://prts.wiki/w/%E6%96%87%E4%BB%B6:%E7%AB%8B%E7%BB%98_%E6%9D%BE%E6%A1%90_1.png",
		"download": "https://media.prts.wiki/8/87/%E7%AB%8B%E7%BB%98_%E6%9D%BE%E6%A1%90_1.png",
		"source": ".local_portraits/makiri.png",
		"prts_sha1": "d5e922f9ac89ff215fdb5e341ad1fbc7bddb66b5",
		"source_sha256": "4cff7a877d4cf1ff4b380e32598ae79e3ac382923af630c4801ca01f53069a5a",
		"size_px": [
			1600,
			1600
		],
		"crop_ltrb": [
			104,
			-19,
			1432,
			666
		],
		"private_path": "res://Assets/Presentation/SAbilityTest/Kill/makiri.png",
		"pixel_sha256": "9ceb99f95b03d02e884a0f6e7ee8dfb52c43fba7a3bf7825b69d66da69faea65",
		"head_ltrb": [
			659,
			6,
			896,
			237
		],
		"focus_px": {
			"face": [
				768,
				160
			],
			"left_shoulder": [
				659,
				307
			],
			"right_shoulder": [
				902,
				320
			],
			"waist": [
				736,
				646
			]
		}
	},
	"platinum": {
		"name": "白金",
		"original_file": "立绘_白金_1.png",
		"operator_page": "https://prts.wiki/w/%E7%99%BD%E9%87%91",
		"file_page": "https://prts.wiki/w/%E6%96%87%E4%BB%B6:%E7%AB%8B%E7%BB%98_%E7%99%BD%E9%87%91_1.png",
		"download": "https://media.prts.wiki/5/56/%E7%AB%8B%E7%BB%98_%E7%99%BD%E9%87%91_1.png",
		"source": "Assets/Presentation/SAbilityTest/avatar_platinum.png",
		"prts_sha1": "0c6c09a63046de8b46b22862ad2916d900409e7f",
		"source_sha256": "fc81cb1b8fc6d31971b89305925b120165b3966f6e7e900d946da64eddaaf5ae",
		"size_px": [
			1024,
			1024
		],
		"crop_ltrb": [
			91,
			-12,
			957,
			434
		],
		"private_path": "res://Assets/Presentation/SAbilityTest/Kill/platinum.png",
		"pixel_sha256": "3b69859da6cef72209732a5adc4b7d437218b7d791a57db0ccd2341f1c5d07fd",
		"head_ltrb": [
			434,
			4,
			606,
			209
		],
		"focus_px": {
			"face": [
				532,
				156
			],
			"left_shoulder": [
				446,
				258
			],
			"right_shoulder": [
				594,
				250
			],
			"waist": [
				479,
				422
			]
		}
	},
	"wayfarer": {
		"name": "旅骨",
		"original_file": "立绘_旅骨_1.png",
		"operator_page": "https://prts.wiki/w/%E6%97%85%E9%AA%A8",
		"file_page": "https://prts.wiki/w/%E6%96%87%E4%BB%B6:%E7%AB%8B%E7%BB%98_%E6%97%85%E9%AA%A8_1.png",
		"download": "https://media.prts.wiki/4/45/%E7%AB%8B%E7%BB%98_%E6%97%85%E9%AA%A8_1.png",
		"source": "Assets/Presentation/SAbilityTest/avatar_wayfarer.png",
		"prts_sha1": "5aae0b845452cf989235b44b69db90d6a70bd7be",
		"source_sha256": "634f2fa25cd3af766b536a2701ccb691a7b68bd7b9760b9bb6fefb266d1fd613",
		"size_px": [
			1716,
			1716
		],
		"crop_ltrb": [
			348,
			178,
			1519,
			782
		],
		"private_path": "res://Assets/Presentation/SAbilityTest/Kill/wayfarer.png",
		"pixel_sha256": "7d3e70002f225babc869ee286467804c9c70fd1f8425d6632b50c1bf9018810a",
		"head_ltrb": [
			872,
			206,
			1057,
			391
		],
		"focus_px": {
			"face": [
				961,
				323
			],
			"left_shoulder": [
				803,
				446
			],
			"right_shoulder": [
				1016,
				467
			],
			"waist": [
				927,
				762
			]
		}
	},
	"istina": {
		"name": "真理",
		"original_file": "立绘_真理_1.png",
		"operator_page": "https://prts.wiki/w/%E7%9C%9F%E7%90%86",
		"file_page": "https://prts.wiki/w/%E6%96%87%E4%BB%B6:%E7%AB%8B%E7%BB%98_%E7%9C%9F%E7%90%86_1.png",
		"download": "https://media.prts.wiki/1/19/%E7%AB%8B%E7%BB%98_%E7%9C%9F%E7%90%86_1.png",
		"source": ".local_portraits/istina.png",
		"prts_sha1": "700cf59e780a82998729d1142d3e4aa8986a21ff",
		"source_sha256": "9df7e82d729abd04f2c7146aff9095a637e0dd2481fbe153185e3be39347bcd1",
		"size_px": [
			1024,
			1024
		],
		"crop_ltrb": [
			186,
			13,
			867,
			428
		],
		"private_path": "res://Assets/Presentation/SAbilityTest/Kill/istina.png",
		"pixel_sha256": "60bfa5c54bdd6ea32169cf73410a394275870103a5cccd44478a03ba3b819ab5",
		"head_ltrb": [
			422,
			32,
			592,
			214
		],
		"focus_px": {
			"face": [
				522,
				157
			],
			"left_shoulder": [
				454,
				262
			],
			"right_shoulder": [
				586,
				275
			],
			"waist": [
				560,
				413
			]
		}
	},
	"fengxu": {
		"name": "风絮",
		"original_file": "立绘_风絮_1.png",
		"operator_page": "https://prts.wiki/w/%E9%A3%8E%E7%B5%AE",
		"file_page": "https://prts.wiki/w/%E6%96%87%E4%BB%B6:%E7%AB%8B%E7%BB%98_%E9%A3%8E%E7%B5%AE_1.png",
		"download": "https://media.prts.wiki/d/d4/%E7%AB%8B%E7%BB%98_%E9%A3%8E%E7%B5%AE_1.png",
		"source": ".local_portraits/fengxu.png",
		"prts_sha1": "1108186437ece2d6dfa301e08b4b4590bbccce77",
		"source_sha256": "66ff98ed378ade5d18c437c168a7b5762991919d5d6ec0a9012d7d99b019852a",
		"size_px": [
			1264,
			1264
		],
		"crop_ltrb": [
			178,
			-8,
			1047,
			490
		],
		"private_path": "res://Assets/Presentation/SAbilityTest/Kill/fengxu.png",
		"pixel_sha256": "e338186a968f4fddd6ad08809ac1c8c3ba1b205bdd079fd1d89274fa448cab9a",
		"head_ltrb": [
			533,
			4,
			719,
			237
		],
		"focus_px": {
			"face": [
				624,
				154
			],
			"left_shoulder": [
				506,
				265
			],
			"right_shoulder": [
				715,
				269
			],
			"waist": [
				628,
				470
			]
		}
	},
	"yunji": {
		"name": "云迹",
		"original_file": "立绘_云迹_1.png",
		"operator_page": "https://prts.wiki/w/%E4%BA%91%E8%BF%B9",
		"file_page": "https://prts.wiki/w/%E6%96%87%E4%BB%B6:%E7%AB%8B%E7%BB%98_%E4%BA%91%E8%BF%B9_1.png",
		"download": "https://media.prts.wiki/c/ca/%E7%AB%8B%E7%BB%98_%E4%BA%91%E8%BF%B9_1.png",
		"source": ".local_portraits/yunji.png",
		"prts_sha1": "99fd9279da76772d372e5fd397bb2b7a196724bd",
		"source_sha256": "a3d368521b957487850279164868b2d10524b5cfc4515f0aae61295e54ff87c0",
		"size_px": [
			1212,
			1212
		],
		"crop_ltrb": [
			114,
			-4,
			1019,
			528
		],
		"private_path": "res://Assets/Presentation/SAbilityTest/Kill/yunji.png",
		"pixel_sha256": "65616c01ab4ec8761cb13b4c17cf2f6439675facde437b9633d1b29124ff376d",
		"head_ltrb": [
			470,
			15,
			651,
			235
		],
		"focus_px": {
			"face": [
				564,
				148
			],
			"left_shoulder": [
				485,
				254
			],
			"right_shoulder": [
				663,
				284
			],
			"waist": [
				561,
				508
			]
		}
	}
}
