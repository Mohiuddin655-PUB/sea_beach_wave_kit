# sea_beach_wave_kit

A beach seen from above: the open sea at the top with swells rolling in, waves washing up the sand one after another and leaving it wet,
and the sand with its grain. A `SeaBeachController` moves the sea; every beach on screen follows one wave clock, so two at once are the
same sea at the same moment.

```dart
final sea = SeaBeachController(); // the sea at rest, its edge 30% down

SeaBeach(controller: sea, palette: SeaBeachPalette.day);

sea.toMiddle();   // the sea's edge in the middle of the screen
sea.toFull();     // the sea all the way over the screen
sea.toNone();     // no sea: the sand alone, the sea gone above the screen
sea.toRest();     // back where it rests
sea.moveTo(.4, duration: const Duration(seconds: 2), curve: Curves.easeOut, freshWave: true);
sea.jumpTo(SeaBeachController.none);
```

`freshWave` sets the waves off on a new round with only the one coming in, for a sea rolling in over dry sand. `meltInto` melts the
sea's colours into a page's as it comes all the way over the screen. With the platform's reduced motion the beach stands still and
the sea moves at once.
