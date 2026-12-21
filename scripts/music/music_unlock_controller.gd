class_name MusicUnlockController
extends RefCounted

# Easter egg: tre pressioni consecutive di RADIO entro 1,5 s sbloccano tutta
# la libreria. Il conteggio si azzera al timeout e alla chiusura del telefono.

const WINDOW_MSEC := 1500

static var _count := 0
static var _last_msec := -1000000


# Restituisce true se QUESTA pressione ha sbloccato qualcosa di nuovo.
static func press() -> bool:
	var now := Time.get_ticks_msec()
	if now - _last_msec > WINDOW_MSEC:
		_count = 0
	_last_msec = now
	_count += 1
	if _count >= 3:
		_count = 0
		if MusicLibrary.all_unlocked():
			return false
		MusicLibrary.unlock_all()
		return true
	return false


static func reset() -> void:
	_count = 0
	_last_msec = -1000000
