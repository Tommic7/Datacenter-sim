class_name RecoverJobs
## People who lost something, from easy to hard. Each brings four disks that hold one file together, so any one of them can
## be missing (RAID 5). What is wrong with a disk:
##   dead     it will never turn again                    board    its circuit board is burnt; one from `boards` that matches brings it back
##   dust     [[x, y, size], …] on the plate, wipe it off    scratch  rings that can never be read
##   old      it stopped long before the others and holds something else; leave it out
## `at` is which disk really belongs in a place when they come in the wrong order. Nothing here can be lost for good.

const LIST: Array[Dictionary] = [
	{ id = "wedding", who = "Rosa", what = "wedding photo", kind = "picture", file = "wedding", pay = 180, year = 2019,
		says = "Our wedding photo was on these four disks. One of them has stopped turning, and now nothing opens.",
		thanks = "That is the lake! I had forgotten the lamps.",
		disks = [{}, { dead = true }, {}, {}] },
	{ id = "bread", who = "The old bakery", what = "bread recipe", kind = "text", pay = 220, year = 2014,
		says = "My father typed in his recipe once. The disks stood in the flour room for years.",
		thanks = "So it was rye. He never told anybody.",
		file = "RYE BREAD, THE WAY WE MAKE IT\nMix 300 g rye flour with 300 g water and a spoon of old dough. Leave it by the oven until morning.\nAdd 500 g wheat flour, 300 g water and 16 g salt. Fold it four times in two hours.\nBake it dark, 50 minutes at 230 degrees. If it is not dark, it is not our bread.",
		disks = [{ dust = [[0.55, -0.35, 0.16], [-0.3, 0.6, 0.12]] }, {}, { dust = [[-0.7, -0.2, 0.13]] }, {}] },
	{ id = "boat", who = "Milan", what = "photo of a boat", kind = "picture", file = "boat", pay = 260, year = 2016,
		says = "Grandfather built that boat himself. Lightning struck the house, and two disks went silent.",
		thanks = "The flag is crooked. It always was.",
		boards = ["HX-40 rev B", "HX-40 rev C", "MK-12 rev C"],
		disks = [{ model = "HX-40 rev C" }, { model = "HX-40 rev C", dead = true }, { model = "HX-40 rev C", board = true }, { model = "HX-40 rev C" }] },
	{ id = "letter", who = "Ines", what = "letter", kind = "text", pay = 240, year = 2009,
		says = "A letter from my grandmother. I took the disks out to dust the case, and I don't know which went where.",
		thanks = "I can hear her say it.",
		file = "Dear Ines,\nThe pear tree has fruit again, after three years of nothing. I told it that I would cut it down, and that seems to have helped.\nCome in September and bring your big bag. I will make the tart with too much butter.\nAnd do not let anybody tell you that you are too old to climb a tree. I was up there yesterday.\nYour grandmother",
		disks = [{}, {}, {}, {}], at = [2, 0, 1, 3] },
	{ id = "lighthouse", who = "The harbour office", what = "photo of the lighthouse", kind = "picture", file = "lighthouse", pay = 320, year = 2012,
		says = "The last photo with the old lamp in it. The disks fell down the stairs, all one hundred and ninety-nine steps.",
		thanks = "It goes on the wall, beside the old lamp.",
		disks = [{ scratch = [1, 2] }, { dust = [[0.5, 0.45, 0.17]] }, { scratch = [6, 7, 8] }, { scratch = [11], dust = [[-0.45, 0.35, 0.12]] }] },
	{ id = "robot", who = "A toy factory", what = "drawing of a robot", kind = "picture", file = "robot", other = "boat", pay = 420, year = 2015, old_year = 2011,
		says = "Our robot was never built, and the drawing is secret. All four disks still turn, but what comes out makes no sense.",
		thanks = "Perfect. Please forget that you saw the director's holiday photo.",
		disks = [{}, {}, { old = true }, {}] },
	{ id = "lemonade", who = "A lemonade maker", what = "secret recipe", kind = "text", pay = 460, year = 2017,
		says = "Only two people knew the recipe, and they no longer speak to each other. The mover mixed up the disks, and one smells burnt.",
		thanks = "Basil! Seventy years, and it was basil. You never read this.",
		file = "SECRET. NUMBER 7.\nFor 100 litres: juice of 240 lemons, 9 kg sugar, 80 litres spring water.\nWarm the sugar with ten litres of the water and the peel of 60 lemons. Do not let it boil.\nWhen it has cooled, hang two handfuls of basil in it for eleven minutes. Not ten and not twelve.\nTell nobody about the basil.",
		boards = ["QT-8 rev A", "QT-80 rev A", "QT-8 rev D"],
		disks = [{ model = "QT-8 rev A", scratch = [3, 4] }, { model = "QT-8 rev A" }, { model = "QT-8 rev A" }, { model = "QT-8 rev A", board = true }], at = [0, 3, 2, 1] },
	{ id = "comet", who = "The observatory", what = "photo of a comet", kind = "picture", file = "comet", other = "lighthouse", pay = 600, year = 2020, old_year = 2013,
		says = "The comet comes back in 6,800 years, so we can't take the photo again. Everything that can be wrong with a disk is wrong here.",
		thanks = "There she is. See you in 6,800 years.",
		boards = ["MK-12 rev C", "MK-12 rev F", "HX-40 rev C"],
		disks = [{ model = "MK-12 rev F", dust = [[0.3, 0.62, 0.15]] }, { model = "MK-12 rev F", board = true }, { model = "MK-12 rev F", old = true }, { model = "MK-12 rev F", dust = [[-0.62, 0.1, 0.12], [0.1, -0.5, 0.1]] }], at = [1, 0, 2, 3] },
]
