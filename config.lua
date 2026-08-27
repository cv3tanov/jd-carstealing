Config = {}

--Направени локаций и различни коли

Config.Lang = 'bg'
Config.Debug = false

Config.NUI = {
    TimeoutBuffer = 10000,
    CacheVersion = '3.0.0'
}

Config.CuffStates = { 'isCuffed', 'cuffed', 'handcuffed', 'isHandcuffed' }

Config.VehicleKeys = {
    System = 'auto', -- auto, vehiclekeys, qb-vehiclekeys, qbx_vehiclekeys, renewed, jd-vehiclekeys, custom, none
    CustomEvent = '',
    CustomExport = ''
}

Config.Logs = {
    Webhook = '',
    Username = 'JD Car Stealing',
    Color = 15158332
}

Config.Security = {
    MissionTimeout = 30 * 60 * 1000,
    MinimumHackTime = 1000,
    HackSessionTimeout = 5 * 60 * 1000,
    SpawnClearRadius = 4.0,
    ScannerDistance = 12.0,
    DeliveryDistance = 10.0,
    DurabilityLoss = 7,
    MarkedMoneyPercent = 40,
    MonitorInterval = 5000,
    MaximumRespawns = 2,
    MaximumSearchDistance = 6000.0,
    MaximumDeliveryDistance = 2500.0,
    CancelOnDeath = true,
    CancelOnCuffed = true,
    PersistMissions = true,
    PersistCooldowns = true,
    AuditLogs = true
}

Config.Admin = {
    ResetCommand = 'carstealingreset',
    StatusCommand = 'carstealingstatus',
    AcePermission = 'jd.carstealing.admin'
}

Config.Dispatch = {
    Type = 'custom', -- custom, ps-dispatch, cd_dispatch, qs-dispatch, none
    Event = 'SendAlert:police'
}

Config.Bridge = {
    Notification = "OX",
    MiniGame = 'path' --  path, spot and math
}

Config.PoliceJob = 'police'
Config.PoliceJobs = 0

Config.Wait = {
    Found = 10000,
    CooldownMin = 900000,
    CooldownMax = 1500000,
    WhenPlayerCanGoSell = 60000
}

Config.Item = { -- Only use this if you require the user to have the item
    UseItem = true,
    DeleteItem = false,
    Name = 'weapon_digiscanner'
}

Config.Payment = {
    type = 'cash',
    min = 850,
    max = 4750
}

Config.Stealing_Cars = {
    Ped = {
        Ped = 'a_m_m_soucent_01',
        Loc = vector4(-2222.905518, -365.8088, 13.321419, 257.909027),
        Animation = {
            dict = "amb@world_human_hang_out_street@female_arms_crossed@base",
            lib = "base"
        }
    },
    Blip = {
        Scale = 1.0
    },
    VehList = {
        'intruder', 'ingot', 'emperor2', 'manana', 'minivan', 'phoenix', 'picador', 'premier', 'primo', 'rancherxl', 'regina',
        'sultan', 'stratum', 'youga', 'tornado3', 'vigero', 'tornado', 'warrener', 'glendale', 'rhapsody', 'panto', 'asterope',
        'baller', 'baller2', 'buffalo', 'blista', 'blista2', 'cavalcade', 'cavalcade2', 'dominator', 'gresley', 'dubsta', 'dukes',
        'dilettante', 'emperor', 'fq2', 'futo', 'fugitive', 'fusilade', 'habanero', 'issi2', 'gauntlet', 'granger', 'landstalker',
        'mesa', 'oracle', 'oracle2', 'patriot', 'penumbra', 'prairie', 'radi', 'ruiner', 'rumpo', 'sabregt', 'seminole', 'stalion',
        'stanier', 'surge', 'tornado2', 'washington', 'zion2', 'huntley', 'pigalle', 'banshee', 'bjxl', 'bullet', 'carbonizzare',
        'coquette', 'feltzer2', 'felon2', 'felon', 'f620', 'infernus', 'jackal', 'ninef', 'ninef2', 'comet2', 'exemplar', 'rapidgt',
        'rocoto', 'superd', 'surano', 'schafter2', 'schwarzer', 'sentinel', 'sentinel2', 'zion', 'serrano', 'voltic', 'jester', 'alpha', 'massacro'
    },
    CarLocalisations = {
        [0] = {
            veh_location = vector4(362.456207, -1900.9855, 24.800631, 230.725174),
            scanner_local = {
                [0] = vec3(357.928375, -1885.966187, 26.167845),
            }
        },
        [1] = {
            veh_location = vector4(1347.074707, -1551.0142, 53.664757, 16.241585),
            scanner_local = {
                [0] = vec3(1369.064209, -1566.795532, 57.649830),
            }
        },
        [2] = {
            veh_location = vector4(1193.905151, -1261.1573, 35.204258, 262.167786),
            scanner_local = {
                [0] = vec3(1192.343384, -1249.197876, 41.235577),
            }
        },
        [3] = {
            veh_location = vector4(372.932343, -767.6975, 29.292669, 1.629775),
            scanner_local = {
                [0] = vec3(392.602173, -831.872559, 30.771742),
            }
        },
        [4] = {
            veh_location = vector4(941.105591, -248.5185, 68.568771, 146.496658),
            scanner_local = {
                [0] = vec3(939.934631, -233.195816, 70.533913),
            }
        },
        [5] = {
            veh_location = vector4(1133.490601, -411.8630, 67.049095, 279.223816),
            scanner_local = {
                [0] = vec3(1150.448364, -400.503510, 73.125778),
            }
        },
        [6] = {
            veh_location = vector4(1226.889893, -482.8701, 66.462318, 182.126877),
            scanner_local = {
                [0] = vec3(1261.317139, -487.205231, 71.499718),
            }
        },
        [7] = {
            veh_location = vector4(1237.607300, -431.7418, 67.763474, 193.846649),
            scanner_local = {
                [0] = vec3(1241.409424, -417.107727, 72.871384),
            }
        },
        [8] = {
            veh_location = vector4(1340.666626, -615.5555, 74.331535, 304.697754),
            scanner_local = {
                [0] = vec3(1334.410767, -595.610229, 75.964302),
            }
        },
        [9] = {
            veh_location = vector4(1389.994141, -605.9355, 74.337860, 47.712395),
            scanner_local = {
                [0] = vec3(1395.425903, -593.060730, 74.208504),
            }
        },
        [10] = {
            veh_location = vector4(219.687134, 758.7981, 204.711319, 83.906151),
            scanner_local = {
                [0] = vec3(246.848587, 766.599670, 204.795700),
            }
        },
        [11] = {
            veh_location = vector4(226.037018, 679.5820, 189.414490, 143.209000),
            scanner_local = {
                [0] = vec3(236.660828, 660.597900, 191.392105),
            }
        },
        [12] = {
            veh_location = vector4(-142.684525, 596.3868, 203.898499, 44.507198),
            scanner_local = {
                [0] = vec3(-135.270355, 578.189087, 196.755508),
            }
        },
        [13] = {
            veh_location = vector4(-408.031342, 561.6992, 124.506554, 153.105453),
            scanner_local = {
                [0] = vec3(-411.407440, 584.989868, 124.615059),
            }
        },
        [14] = {
            veh_location = vector4(-478.967407, 597.5649, 127.556122, 92.252136),
            scanner_local = {
                [0] = vec3(-450.413757, 592.013367, 129.528870),
            }
        },
        [15] = {
            veh_location = vector4(-708.501404, 651.4630, 155.175278, 343.521088),
            scanner_local = {
                [0] = vec3(-694.343018, 629.513062, 156.244354),
            }
        },
        [21] = {
            veh_location = vector4(-735.251526, 798.7788, 213.473114, 33.181561),
            scanner_local = {
                [0] = vec3(-779.960449, 792.360168, 215.805054),
            }
        },
        [16] = {
            veh_location = vector4(-1022.445862, 813.8310, 172.204239, 198.964600),
            scanner_local = {
                [0] = vec3(-1006.359558, 833.540649, 174.131821),
            }
        },
        [17] = {
            veh_location = vector4(-1359.385254, 553.4184, 129.783051, 41.958191),
            scanner_local = {
                [0] = vec3(-1327.196899, 554.084900, 125.731491),
            }
        },
        [18] = {
            veh_location = vector4(-1486.188232, 527.8835, 118.272118, 234.101517),
            scanner_local = {
                [0] = vec3(-1518.491577, 535.848450, 120.104065),
            }
        },
        [19] = {
            veh_location = vector4(-1788.816284, 456.2431, 128.307938, 80.028458),
            scanner_local = {
                [0] = vec3(-1788.548584, 425.083527, 124.074982),
            }
        },
        [20] = {
            veh_location = vector4(-2311.471191, 282.5734, 169.467026, 57.597225),
            scanner_local = {
                [0] = vec3(-2278.939941, 265.819672, 185.742645),
            }
        }
        
    },
    CarDeposit = {
        [0] = vector4(125.9712, -2203.2930, 6.0333, 359.5962),
        [1] = vector4(89.7125, -1745.3871, 30.0871, 312.7146),
        [2] = vector4(455.0675, -1699.3125, 29.3873, 328.6909),
        [3] = vector4(483.5880, -1312.2823, 29.2090, 289.7550),
        [4] = vector4(-1160.857910, -1986.3069, 13.160360, 222.651962),
        [5] = vector4(-447.829071, -2182.0840, 10.313541, 298.664673),
        [6] = vector4(96.727509, -2218.3508, 6.171205, 108.481079),
        [7] = vector4(908.632996, -2534.9006, 28.316010, 171.066742),
        [8] = vector4(1620.631958, -2259.0244, 106.612984, 346.682800),
        [9] = vector4(-111.640030, -1457.9000, 33.490437, 293.551300),
        [10] = vector4(-1270.666016, -1319.7163, 4.080826, 98.893326),
        [11] = vector4(-1585.118652, -838.7110, 9.955714, 51.635609)
    }
}


