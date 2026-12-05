# radio_auto_channel

Small helper on top of **pma-voice** (resource name `pma`): sitting in a vehicle of
class 18 (emergency) puts you on radio channel 1 and restores your previous channel
when you leave. `/radio <1-1000>` joins a channel, `/radio` leaves; leaving manually
while in a police car stays off the radio until you exit. Also turns mic clicks on and
shows a short voice-controls hint on first spawn.
