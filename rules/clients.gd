class_name Clients
## Who can call, what they want, and what a need means. Only facts here: rules/parts/customers.gd does the work.

## busy: [quiet level, then peaks of [hour, hours wide, height]]. How busy they are through the day, 0 to 1.
## wishes: one after the other. Each: say (why they ask), cores, disks (terabytes), needs, after (proofs they want to have seen).
## likes: what they look at when they visit. See CustomersPart.NOTICED.
const LIST := {
	bakery = { name = "Bakery web shop", busy = [0.08, [6.0, 2.2, 0.92], [16.0, 1.6, 0.35]], likes = ["spare", "tidy"], wishes = [
		{ say = "People order bread at night. The shop has to be awake before we are.", cores = 4 },
		{ say = "We take card payments now, so we may not share a server with others.", cores = 6, needs = ["own"] },
		{ say = "Easter is our biggest week. A server that dies then costs us two hundred cakes.", cores = 12, needs = ["spare"], after = ["server"] },
	] },
	school = { name = "Village school", busy = [0.05, [8.5, 1.3, 0.95], [13.0, 2.0, 0.6]], likes = ["tidy", "labels"], wishes = [
		{ say = "At half past eight every class logs in at once. After four nobody does.", cores = 6 },
		{ say = "Pupils hand in videos now, and our old disk is full.", cores = 8, disks = 60 },
		{ say = "Exams are online this year. They cannot stop halfway.", cores = 14, disks = 60, needs = ["spare"], after = ["server"] },
	] },
	photos = { name = "Wedding photographer", busy = [0.1, [21.0, 2.4, 0.9]], likes = ["tidy", "cool"], wishes = [
		{ say = "Every wedding is two thousand photos.", disks = 60 },
		{ say = "You cannot repeat a wedding. I want every photo on two servers.", disks = 70, needs = ["copies"], after = ["files"] },
		{ say = "Couples now choose their photos online, all in the same evening.", cores = 14, disks = 90, needs = ["copies"], after = ["files"] },
	] },
	bus = { name = "Bus timetable app", busy = [0.12, [7.8, 1.5, 0.88], [17.3, 1.8, 0.85]], likes = ["spare", "paths"], wishes = [
		{ say = "Everybody looks at eight in the morning and at half past five.", cores = 8 },
		{ say = "Snow is when people need us most, and also when power fails.", cores = 12, needs = ["feeds"], after = ["feed"] },
		{ say = "The signs at the stops show live times now. One dead switch would blank them all.", cores = 18, needs = ["feeds", "switches"], after = ["feed", "switch"] },
	] },
	podcast = { name = "Podcast archive", busy = [0.2, [7.5, 1.6, 0.7], [18.0, 2.0, 0.8]], likes = ["cool", "labels"], wishes = [
		{ say = "Eleven years of episodes, and people still play the first one.", disks = 80 },
		{ say = "If a server breaks, we need a second copy on another one.", disks = 100, needs = ["copies"], after = ["files"] },
		{ say = "We want every episode searchable by what was said in it.", cores = 16, disks = 120, needs = ["copies"], after = ["files"] },
	] },
	dentist = { name = "Dentist's booking system", busy = [0.1, [10.0, 3.0, 0.8], [15.0, 2.5, 0.6]], likes = ["tidy", "spare"], wishes = [
		{ say = "Bookings and X-rays, that is all.", cores = 4, disks = 20 },
		{ say = "X-rays are medical records. I may not keep them on a shared server.", cores = 6, disks = 40, needs = ["own"] },
		{ say = "The law makes me keep records for years. One broken server cannot be the end of them.", cores = 8, disks = 60, needs = ["own", "copies"], after = ["files"] },
	] },
	studio = { name = "Small game studio", busy = [0.1, [20.0, 3.0, 0.4]], likes = ["paths", "cool"], wishes = [
		{ say = "Two people play our game today. On launch day we hope for more.", cores = 12, disks = 20 },
		{ say = "The launch worked. Players are online every evening.", cores = 18, disks = 30, needs = ["spare"], after = ["server"] },
		{ say = "Our next game is bigger, and a power fault would be in the news.", cores = 28, disks = 50, needs = ["spare", "feeds"], after = ["server", "feed"] },
	] },
	library = { name = "Town library", busy = [0.08, [15.0, 3.5, 0.75]], likes = ["labels", "spare"], wishes = [
		{ say = "The catalogue and the old newspapers. We are busiest after school.", cores = 4, disks = 80 },
		{ say = "We are scanning the oldest maps, and the paper is falling apart.", cores = 4, disks = 110, needs = ["copies"], after = ["files"] },
		{ say = "What people borrow is private. I promised that nobody else can look.", cores = 8, disks = 130, needs = ["copies", "own"], after = ["files"] },
	] },
	weather = { name = "Weather station network", busy = [0.55], likes = ["cool", "paths"], wishes = [
		{ say = "Sixty stations send a reading every minute. We have no quiet hours.", cores = 8, disks = 30 },
		{ say = "We warn farmers about storms. A storm is a bad moment to go offline.", cores = 14, disks = 60, needs = ["feeds"], after = ["feed"] },
		{ say = "We forecast each valley by itself now, day and night.", cores = 24, disks = 80, needs = ["feeds", "cool"], after = ["feed"] },
	] },
	tickets = { name = "Ticket seller", busy = [0.12, [10.0, 0.9, 0.88], [20.0, 2.5, 0.35]], likes = ["spare", "paths"], wishes = [
		{ say = "At ten sharp, everyone wants the same seats. By eleven it is quiet.", cores = 18, after = ["server"] },
		{ say = "One switch died in the middle of a sale at our old host.", cores = 26, needs = ["switches", "spare"], after = ["server", "switch"] },
		{ say = "Forty thousand people buy from us now.", cores = 36, needs = ["feeds", "switches", "spare"], after = ["feed", "server", "switch"] },
	] },
	hospital = { name = "Regional hospital", busy = [0.6, [11.0, 4.0, 0.35]], likes = ["paths", "labels"], wishes = [
		{ say = "First the staff rota. If that stays up, we will talk about more.", cores = 8, disks = 20, needs = ["feeds"], after = ["feed"] },
		{ say = "You kept your word. Now patient files, always in two places.", cores = 14, disks = 80, needs = ["feeds", "own", "copies"], after = ["feed", "files"] },
		{ say = "Doctors read scans here at night. No single fault may stop that.", cores = 26, disks = 120, needs = ["feeds", "copies", "switches", "spare"], after = ["feed", "files", "switch", "server"] },
	] },
	film = { name = "Film editor", busy = [0.12, [0.0, 5.0, 0.85]], likes = ["cool", "tidy"], wishes = [
		{ say = "Raw footage is enormous. I work after midnight.", cores = 4, disks = 120, after = ["restart"] },
		{ say = "The only master copy scares me.", cores = 8, disks = 130, needs = ["copies"], after = ["files"] },
	] },
	lab = { name = "University lab", busy = [0.7], likes = ["cool", "spare"], wishes = [
		{ say = "Students queue for days on the campus machines.", cores = 16, after = ["restart"] },
		{ say = "The model trains for two weeks. A hot server slows it down.", cores = 28, disks = 40, needs = ["cool"], after = ["server"] },
	] },
	office = { name = "Accounting office", busy = [0.08, [9.5, 2.0, 0.7], [14.5, 2.0, 0.75]], likes = ["labels", "tidy"], wishes = [
		{ say = "Our whole office works on it from nine to five.", cores = 6, disks = 30, after = ["restart"] },
		{ say = "In March everybody's taxes are due at once.", cores = 14, disks = 40, needs = ["spare"], after = ["server"] },
	] },
	bank = { name = "Savings bank", busy = [0.3, [12.0, 4.0, 0.6]], likes = ["paths", "spare"], wishes = [
		{ say = "We start with the website, on servers of its own.", cores = 10, needs = ["own", "feeds"], after = ["feed", "server"] },
		{ say = "Now the accounts themselves. Nothing may stop them.", cores = 24, disks = 60, needs = ["own", "feeds", "switches", "copies", "spare"], after = ["feed", "server", "switch", "files"] },
	] },
}

## What a customer can ask for besides cores and disks. more: how much of the price it adds.
## proof: what shows that you can do it, so that you may promise it to anybody.
const NEEDS := {
	spare = { name = "One server may die", about = "If any one server stops, the others have room for its work. Files need a second copy for that.", more = 0.35, proof = "server" },
	copies = { name = "Every file twice", about = "All files are on two different storage servers.", more = 0.45, proof = "files" },
	feeds = { name = "Both power feeds", about = "Their servers keep running when one feed fails.", more = 0.25, proof = "feed" },
	switches = { name = "Two switches", about = "Their servers keep their network when one switch dies.", more = 0.25, proof = "switch" },
	own = { name = "Servers of their own", about = "No other customer runs on the same servers.", more = 0.6, proof = "" },
	cool = { name = "Always cool", about = "Their servers never breathe air above 27 degrees.", more = 0.2, proof = "" },
}

static func wish(client: String, n: int) -> Dictionary:
	var all: Array = LIST[client].wishes
	if n >= all.size(): return {}
	return { say = "", cores = 0, disks = 0, needs = [], after = [] }.merged(all[n], true)

## How busy this customer is, 0 to 1, in each half hour of the day.
static func day(client: String) -> PackedFloat32Array:
	if _days.has(client): return _days[client]
	var out := PackedFloat32Array()
	var busy: Array = LIST[client].busy
	for i in 48:
		var v: float = busy[0]
		for peak: Array in busy.slice(1):
			var away := absf(i / 2.0 - peak[0])
			away = minf(away, 24.0 - away)
			v += peak[2] * exp(-away * away / (2.0 * peak[1] * peak[1]))
		out.append(minf(v, 1.0))
	_days[client] = out
	return out
static var _days := {}
