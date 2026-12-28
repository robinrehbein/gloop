class_name VillageGuests
extends RefCounted
## Friendly visits to the own village, kept in the same book as the raids. Whoever sang or left a gift
## there comes by boat the next time the tribe plays, and the way back leads to their village.
## Without a server the chief of a bot village pays a visit after a feast there.

const KEEP: int = 4
const DAY: int = 86400
## What is in the basket of a guest.
const BASKET_FOOD: int = 12


## Puts visits from the server into the book. Each one is news exactly once.
static func take(book: Dictionary, raw: Variant) -> void:
	if not (raw is Array):
		return
	var known: int = int(book.get("guest_known", 0))
	var fresh: Array = []
	for entry: Variant in (raw as Array).slice(0, 10):
		if not (entry is Dictionary):
			continue
		var one: Dictionary = _clean(entry as Dictionary)
		if int(one["id"]) > int(book.get("guest_known", 0)):
			fresh.append(one)
			known = maxi(known, int(one["id"]))
	fresh.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["id"]) < int(b["id"]))
	book["guest_known"] = known
	book["guests"] = (waiting(book) + fresh).slice(-KEEP)


static func _clean(e: Dictionary) -> Dictionary:
	var look: Dictionary = {}
	if e.get("look") is Dictionary and not (e["look"] as Dictionary).is_empty():
		look = CreatureDNA.sanitize((e["look"] as Dictionary).duplicate(true))
	var one: Dictionary = {"id": _whole(e.get("id")), "by": str(e.get("by", "@Gloop")).left(32), "look": look,
		"friends": clampi(_whole(e.get("friends")), 0, RaidVisit.HOSTS), "gift": e.get("gift") is bool and bool(e["gift"]), "at": _whole(e.get("at"))}
	if e.get("back") is Dictionary:
		var theirs: Dictionary = RaidHome.from_server((e["back"] as Dictionary).get("village"), look)
		if not theirs.is_empty():
			one["back"] = {"id": str((e["back"] as Dictionary).get("id", "")).left(64), "rev": _whole((e["back"] as Dictionary).get("rev")), "handle": one["by"], "village": theirs}
	return one


static func _whole(raw: Variant) -> int:
	return int(raw) if raw is int or (raw is float and is_finite(raw as float)) else 0


## Guests that were not welcomed yet, oldest first.
static func waiting(book: Dictionary) -> Array:
	var raw: Variant = book.get("guests")
	return (raw as Array).filter(func(one: Variant) -> bool: return one is Dictionary and (one as Dictionary).has("by")) if raw is Array else []


## A feast in a bot village: its chief will return the visit.
static func remember(book: Dictionary, village: Dictionary, now: int) -> void:
	book["feast"] = {"village": village, "at": now}


## At most once a day a bot chief comes. Puts the visit into the book.
static func bot_comes(book: Dictionary, now: int) -> bool:
	var feast: Variant = book.get("feast")
	if not (feast is Dictionary) or not ((feast as Dictionary).get("village") is Dictionary) or now / DAY == int(book.get("hosted", 0)) / DAY:
		return false
	var home: Dictionary = (feast as Dictionary)["village"]
	book["hosted"] = now
	book.erase("feast")
	# The chief looks like the one the player met there.
	var look: Dictionary = CreatureDNA.generate_random_species(int(home.get("looks", 1)), "creature", "random")
	book["guests"] = (waiting(book) + [{"id": 0, "by": "%s aus %s" % [str(home.get("chief", "Häuptling")), str(home.get("name", "Dorf"))], "look": look,
		"friends": RaidVisit.HOSTS, "gift": true, "at": now, "back": {"id": "", "rev": 0, "handle": str(home.get("name", "Dorf")), "village": home}}]).slice(-KEEP)
	return true


## Marks a guest as welcomed. False if that happened before, so the basket is never emptied twice.
static func welcome(book: Dictionary, guest: Dictionary) -> bool:
	var all: Array = waiting(book)
	for one: Dictionary in all:
		if int(one.get("id", 0)) == int(guest.get("id", 0)) and int(one.get("at", 0)) == int(guest.get("at", 0)) and one["by"] == guest["by"]:
			all.erase(one)
			book["guests"] = all
			if guest.get("back") is Dictionary:
				book["invite"] = guest["back"]
			return true
	return false


## Where the boat goes for a visit in return, or {}. Asking takes the invitation out of the book.
static func take_invite(book: Dictionary) -> Dictionary:
	var invite: Variant = book.get("invite")
	book.erase("invite")
	return invite if invite is Dictionary and (invite as Dictionary).get("village") is Dictionary and ((invite["village"] as Dictionary).get("items") is Array) else {}


## What the guest did in the village, as a sentence for the player.
static func words(guest: Dictionary) -> String:
	var friends: int = int(guest.get("friends", 0))
	if int(guest.get("id", 0)) == 0:
		return "%s kommt zum Gegenbesuch!" % guest["by"]
	var did: String = "hat dir ein Geschenk dagelassen" if friends == 0 else ("hat in deinem Dorf mit allen gefeiert" if friends >= RaidVisit.HOSTS else "hat in deinem Dorf %s gewonnen" % ("einen Freund" if friends == 1 else "%d Freunde" % friends))
	return "%s %s!" % [guest["by"], did]
