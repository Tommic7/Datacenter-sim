class_name Modes
## The ways to play. A mode is only a set of changed rules: rules in here win over the parts' own numbers,
## and the player's own changes win over these.

const LIST := {
	realistic = { name = "Realistic", about = "Real numbers and real consequences.", rules = {} },
	easy = { name = "Easy", about = "More money, and mistakes cost less.", rules = { start_cash = 10000.0, breakers = false, hackers = "warn", rivals = false } },
	sandbox = { name = "Sandbox", about = "Everything is free and nothing is locked.", rules = { place = "room", money = false, locks = false, hackers = "off", rivals = false } },
}
