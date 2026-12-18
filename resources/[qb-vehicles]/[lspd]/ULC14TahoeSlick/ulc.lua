
--[[ 
  Ultimate Lighting Controller Config
  the ULC resource is required to use this configuration
  get the resource here: https://github.com/Flohhhhh/ultimate-lighting-controller/releases/latest
  To learn how to setup and use ULC visit here: https://docs.dwnstr.com/ulc/overview
]]
                
return {names = {"ULC14TahoeSlick"},
  steadyBurnConfig = {
    forceOn = false, useTime = false,
    disableWithLights = false,
    sbExtras = {}
  },
  parkConfig = {
    usePark = true,
    useSync = true,
    syncWith = {"ULC20FPIU","ULC20FPIUSLICK","ULC20DUR","ULC20DURSlick","ULC13FPIU","ULC13FPIUSlick","ULC20Charger","ULC20ChargerSlick"},
    pExtras = {3},
    dExtras = {11}
  },
  hornConfig = {
    useHorn = false,
    hornExtras = {},
    disableExtras = {}
  },
  brakeConfig = {
    useBrakes = false,
    speedThreshold = 3,
    brakeExtras = {},
    disableExtras = {}
  },
  reverseConfig = {
    useReverse = false,
    reverseExtras = {},
    disableExtras = {}
  },
  doorConfig = {
    useDoors = false,
    driverSide = {enable = {}, disable = {}},
    passSide = {enable = {}, disable = {}},
    trunk = {enable ={}, disable = {}}
  }, 
  buttons = {
    {label = "CR1", key = 1, color = "green", extra = 2, linkedExtras = {10}, oppositeExtras = {}, offExtras = {}, repair = false},
		{label = "CR2", key = 2, color = "green", extra = 7, linkedExtras = {9}, oppositeExtras = {}, offExtras = {}, repair = false},
		{label = "Stage 1", key = 3, color = "green", extra = 11, linkedExtras = {}, oppositeExtras = {}, offExtras = {3}, repair = false}
  },
  stages = {
    useStages = true,
    stageKeys = {1,2,3},
  },
  defaultStages = {
    useDefaults = true,
    enableKeys = {3},
    disableKeys = {}
  }
}