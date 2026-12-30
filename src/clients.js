/* The customers and what they come back for. Each has wishes in order; a wish is offered once the one before it is online and
   the player has proved what they care about. Nothing here depends on the clock.
   CLIENTS.add({ id, who, curve, wishes: [{ say, compute, storage, gpu, rooms, need: [need ids], after: [proof ids], rescued: rescue id }] })
   say: why they ask, in their own words. rooms: ids of people in the building who must have Wi-Fi.
   curve: [quiet level, then peaks: hour, hours wide, height]. Without one they keep their cores to themselves all day. */
(function (root) {
  'use strict';
  const LIST = [], CLIENTS = root.CLIENTS = { LIST, add(c) { const i = LIST.findIndex((x) => x.id === c.id); if (i < 0) LIST.push(c); else LIST[i] = c; return c; }, get: (id) => LIST.find((c) => c.id === id), named: (who) => LIST.find((c) => c.who === who) };
  const add = CLIENTS.add;

  add({ id: 'bakery', who: 'A bakery’s web shop', curve: [0.08, [6, 2.2, 0.92], [16, 1.6, 0.35]], wishes: [
    { say: 'People order bread at night and we bake it at five. The web shop has to be awake before we are.', compute: 4 },
    { say: 'We take card payments now. The card company says our servers may not share a network with strangers.', compute: 6, need: ['own'] },
    { say: 'Easter is our biggest week. At our old host the power failed and we lost two hundred cake orders.', compute: 14, need: ['own', 'feeds'], after: ['feed'] },
  ] });
  add({ id: 'school', who: 'The village school', curve: [0.05, [8.5, 1.3, 0.95], [13, 2, 0.6]], wishes: [
    { say: 'At half past eight every class logs in at once. After four o’clock nobody touches it.', compute: 6 },
    { say: 'Pupils hand in videos now instead of essays. Our old disk was full by the autumn break.', compute: 8, storage: 90 },
    { say: 'Parents asked who else can reach their children’s marks. I want to be able to say: nobody.', compute: 12, storage: 110, need: ['own'], after: ['private'] },
  ] });
  add({ id: 'photos', who: 'A wedding photographer', curve: [0.1, [21, 2.4, 0.9]], wishes: [
    { say: 'Every wedding is two thousand photos. I upload them at night, when the guests have gone home.', storage: 60 },
    { say: 'You cannot repeat a wedding. I sleep better when every photo is on two different servers.', storage: 80, need: ['copies'], after: ['disk'] },
    { say: 'Couples now choose their photos online, all in the same evening. My gallery cannot keep up.', compute: 16, storage: 100, need: ['copies'], after: ['disk'] },
  ] });
  add({ id: 'bus', who: 'A bus timetable app', curve: [0.12, [7.8, 1.5, 0.88], [17.3, 1.8, 0.85]], wishes: [
    { say: 'Everybody looks at eight in the morning and again at half past five. In between, hardly anyone.', compute: 8 },
    { say: 'Snow is when people need us most, and it is also when the power fails.', compute: 12, need: ['feeds'], after: ['feed'] },
    { say: 'We show live delays on the signs at the stops now. One dead switch would blank every sign in town.', compute: 20, need: ['feeds', 'switches'], after: ['feed', 'switch'] },
  ] });
  add({ id: 'podcast', who: 'A podcast archive', curve: [0.2, [7.5, 1.6, 0.7], [18, 2, 0.8]], wishes: [
    { say: 'Eleven years of episodes, and people still play the first one. It all has to stay online.', storage: 80 },
    { say: 'Some of these voices have died. If a server breaks, I need a second copy on another one.', storage: 120, need: ['copies'], after: ['disk'] },
    { say: 'We want every episode searchable by what was said in it. That takes computing power, not just disks.', compute: 18, storage: 140, need: ['copies'], after: ['disk'] },
  ] });
  add({ id: 'dentist', who: 'A dentist’s booking system', curve: [0.1, [10, 3, 0.8], [15, 2.5, 0.6]], wishes: [
    { say: 'Bookings and X-rays, that is all. My receptionist only calls you when it is slow.', compute: 4, storage: 20 },
    { say: 'X-rays are medical records. I may not keep them on a network that other companies are on.', compute: 6, storage: 40, need: ['own'], after: ['private'] },
    { say: 'The law makes me keep records for years. One broken server cannot be the end of them.', compute: 8, storage: 60, need: ['own', 'copies'], after: ['private', 'disk'] },
  ] });
  add({ id: 'studio', who: 'A small game studio', curve: [0.1, [20, 3, 0.4]], wishes: [
    { say: 'Two people play our game today. On launch day we hope for a lot more.', compute: 12, storage: 20 },
    { say: 'The launch worked! Players are online every evening, and they would be furious if we went down.', compute: 24, storage: 40, need: ['feeds'], after: ['feed'] },
    { say: 'The next game is bigger. Working out its lighting takes our own computers a whole weekend.', compute: 24, storage: 60, gpu: 4, need: ['feeds'], after: ['feed', 'cool'] },
  ] });
  add({ id: 'library', who: 'The town library', curve: [0.08, [15, 3.5, 0.75]], wishes: [
    { say: 'The catalogue and the old newspapers. We are busiest after school.', compute: 4, storage: 80 },
    { say: 'We are scanning the town’s oldest maps. The paper is falling apart, so the scans must survive.', compute: 4, storage: 150, need: ['copies'], after: ['disk'] },
    { say: 'What people borrow is private. I promised our readers that nobody else can look.', compute: 8, storage: 160, need: ['copies', 'own'], after: ['disk', 'private'] },
  ] });
  add({ id: 'weather', who: 'A weather station network', curve: [0.55], wishes: [
    { say: 'Sixty stations send a reading every minute, day and night. We have no quiet hours.', compute: 8, storage: 30 },
    { say: 'We warn farmers about frost and storms. A storm is a bad moment to go offline.', compute: 14, storage: 60, need: ['feeds'], after: ['feed'] },
    { say: 'We want to forecast each valley by itself. Those cards run flat out for hours and slow down when hot.', compute: 14, storage: 80, gpu: 6, need: ['feeds', 'cool'], after: ['feed', 'cool'] },
  ] });
  add({ id: 'tickets', who: 'A ticket seller', curve: [0.12, [10, 0.9, 0.88], [20, 2.5, 0.35]], wishes: [
    { say: 'At ten o’clock sharp, everyone wants the same seats. By eleven it is quiet again.', compute: 20, after: ['feed'] },
    { say: 'At our old host one switch died mid-sale, and the hall stayed half empty. No band forgives that twice.', compute: 32, need: ['feeds', 'switches'], after: ['feed', 'switch'] },
    { say: 'We hold card details for forty thousand people. The auditor wants us on a network of our own.', compute: 40, need: ['feeds', 'switches', 'own'], after: ['feed', 'switch', 'private'] },
  ] });
  add({ id: 'hospital', who: 'A regional hospital', curve: [0.6, [11, 4, 0.35]], wishes: [
    { say: 'This is our test. If the staff rota stays up through a power fault, we will talk about more.', compute: 8, storage: 20, need: ['feeds'], after: ['feed'] },
    { say: 'You kept your word. Now patient files: alone on their network, and always in two places.', compute: 16, storage: 120, need: ['feeds', 'own', 'copies'], after: ['feed', 'private', 'disk'] },
    { say: 'Doctors read scans here at night. No single fault may stop that, and that includes a hot room.', compute: 32, storage: 160, need: ['feeds', 'own', 'copies', 'switches', 'cool'], after: ['private', 'disk', 'switch', 'cool', 'grid'] },
  ] });
  add({ id: 'film', who: 'A film editor', curve: [0.12, [0, 5, 0.85]], wishes: [
    { say: 'Raw footage is enormous. I work after midnight, when nobody phones me.', storage: 150, after: ['feed'] },
    { say: 'The director changes one colour and I have to render the whole film again. My laptop gives up.', storage: 170, gpu: 4, after: ['cool'] },
    { say: 'I want to show cuts in your lounge, off my tablet. And the only master copy scares me.', storage: 180, gpu: 4, rooms: ['w2'], need: ['copies'], after: ['cool', 'private', 'disk'] },
  ] });
  add({ id: 'lab', who: 'A university lab', curve: [0.7], wishes: [
    { say: 'Our students queue for days on the campus machines. We can work whenever you have room.', compute: 16, after: ['feed'] },
    { say: 'The model trains for two weeks. If a hot card slows down, so does the whole experiment.', compute: 16, storage: 40, gpu: 8, need: ['cool'], after: ['cool'] },
    { say: 'We would like to test small sensors in your workshop. They only speak Wi-Fi and never stop talking.', compute: 20, storage: 120, gpu: 8, rooms: ['w3'], need: ['cool'], after: ['cool', 'private'] },
  ] });
  add({ id: 'office', who: 'The office next door', curve: [0.06, [9.5, 2.5, 0.8], [14, 2.5, 0.75]], wishes: [
    { say: 'We share a wall with you and our internet is dreadful. Could your Wi-Fi reach our desks?', rooms: ['w1'], after: ['private'] },
    { say: 'Our files could live with you too. But our visitors use this Wi-Fi, so keep the two apart.', compute: 4, storage: 40, rooms: ['w1'], need: ['own'], after: ['private'] },
    { say: 'We walk while we phone. The call drops at the corridor, every single time.', compute: 4, storage: 60, rooms: ['w1', 'w2', 'w4'], need: ['own'], after: ['private'] },
  ] });
  add({ id: 'bank', who: 'A savings bank', curve: [0.25, [12, 4, 0.6]], wishes: [
    { say: 'We begin with the branch appointment page. Our inspector will still ask how it is protected.', compute: 12, need: ['feeds', 'own'], after: ['private', 'feed', 'switch'] },
    { say: 'Now the statements. If one part fails, customers must not notice, and nothing may be lost.', compute: 24, storage: 80, need: ['feeds', 'own', 'switches', 'copies'], after: ['private', 'switch', 'disk', 'grid'] },
    { say: 'Our inspector reads your temperature log as well. Hot machines fail early, and she knows it.', compute: 48, storage: 120, need: ['feeds', 'own', 'switches', 'copies', 'cool'], after: ['switch', 'disk', 'cool', 'grid', 'restart'] },
  ] });
  // people met in a rescue
  add({ id: 'clinic', who: 'The village clinic', curve: [0.15, [9, 2, 0.7], [16, 3, 0.6]], wishes: [
    { say: 'You found that fibre when nobody else could. We would rather be with you.', compute: 8, storage: 20, need: ['feeds'], rescued: 'fibre' },
  ] });
  add({ id: 'premiere', who: 'A film studio', curve: [0.2, [2, 5, 0.8]], wishes: [
    { say: 'You saved our premiere. The next film is yours to render.', gpu: 8, need: ['cool'], rescued: 'breaker', after: ['cool'] },
  ] });
  if (typeof module !== 'undefined') module.exports = CLIENTS;
})(typeof window !== 'undefined' ? window : globalThis);
