class_name RouterPort
extends Node
## Asks the router (UPnP) to let the game's port in from the internet, so
## friends can join without anybody setting up the router by hand, and closes
## it again when the game quits. Asking takes seconds, so it runs beside the
## game. Not every router allows it.

enum State { CLOSED, ASKING, OPEN, FAILED }

const LOOK_FOR := 1000  ## ms to wait for the router (it is asked several times)
const LEASE := 12 * 60 * 60  ## seconds, should the game never get to close it

signal changed

var state := State.CLOSED
var address := ""  ## of the router on the internet
var problem := ""

var _port := 0
var _thread: Thread
var _quit := Semaphore.new()


func open(port: int) -> void:
	if _port == port and state != State.FAILED:
		return  # (stays open between games)
	_close()
	_port = port
	state = State.ASKING
	_thread = Thread.new()
	_thread.start(_ask.bind(port, _quit))


func _exit_tree() -> void:
	_close()


func _close() -> void:
	if _thread:
		_quit.post()
		_thread.wait_to_finish()
	_thread = null
	_quit = Semaphore.new()
	_port = 0
	state = State.CLOSED


## (On its own thread.)
func _ask(port: int, quit: Semaphore) -> void:
	var upnp := UPNP.new()
	if upnp.discover(LOOK_FOR) != UPNP.UPNP_RESULT_SUCCESS \
			or upnp.get_gateway() == null or not upnp.get_gateway().is_valid_gateway():
		_tell.call_deferred(port, State.FAILED, "", "The router did not answer (its UPnP may be off).")
		return
	var ip := upnp.query_external_address()
	if not is_public(ip):
		_tell.call_deferred(port, State.FAILED, "", "Your internet provider shares one address between houses.")
		return
	var what := "Citizen Burger Disorder"
	if upnp.add_port_mapping(port, port, what, "UDP", LEASE) != UPNP.UPNP_RESULT_SUCCESS \
			and upnp.add_port_mapping(port, port, what, "UDP") != UPNP.UPNP_RESULT_SUCCESS:
		_tell.call_deferred(port, State.FAILED, "", "The router did not open the port.")
		return
	_tell.call_deferred(port, State.OPEN, ip, "")
	quit.wait()
	upnp.delete_port_mapping(port, "UDP")


func _tell(port: int, new_state: State, ip: String, why: String) -> void:
	if port != _port:
		return
	state = new_state
	address = ip
	problem = why
	changed.emit()


## Whether the internet can get to this address: not one of a home network,
## or of a provider that puts many houses behind one address (100.64-127).
static func is_public(ip: String) -> bool:
	var n := ip.split(".")
	if n.size() != 4 or not ip.is_valid_ip_address():
		return false
	var a := n[0].to_int()
	var b := n[1].to_int()
	return not (a == 0 or a == 10 or a == 127 or (a == 172 and b >= 16 and b <= 31) or (a == 192 and b == 168) \
			or (a == 100 and b >= 64 and b <= 127) or (a == 169 and b == 254))
