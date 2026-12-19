VOICES
======

Voice packs swap out her sounds: breathing, gagging, coughing and so on. This is the folder they go in.


INSTALLING A VOICE
------------------

1. Drop the voice into this folder. It can be either:

     - a .swf voice pack made for the Loader (an audioreplacer mod)
     - a folder full of sound files (some audioreplacer mods have a source/ folder: copy it here and rename it to the voice's name)

2. Start the game, open the menu and go to Her > Voice.

3. Pick the voice from the list. Press the play button next to it to hear a sample.

If the game was already running, the new voice won't be in the list yet. Open "Fine-tune" in the same spot and press
"Rescan".

By default the voice you pick is used for every character. Turn on "Only for her" if you want it just for the one
you're playing with. You can also mix voices: under "Fine-tune", breathing, gagging, coughing and the rest can each
use a different one.


MAKING YOUR OWN
---------------

A voice is just a folder of sound files (.mp3, .ogg or .wav), sorted into subfolders by what they're for:

  Mods/Voices/
    My voice/
      gag/
        whatever.mp3
        another one.mp3
      cough/
        cough.wav

The name of the main folder ("My voice" in the example above) is what shows up in the game. The subfolders have to use the names below, 
but the sound files can be called anything, and you can add as many as you like. The game picks one at random each time.

  Breathing
    normalBreath    regular breathing
    fastBreath      out of breath
    quietBreath     calm breathing
    breatheIn       breathing in
    suddenBreath    gasping for air

  Gagging and coughing
    gag             gagging
    cough           coughing with him in her mouth
    openCough       coughing after he pulls out

  Throat
    down            him pushing in
    held            being held down
    swallow         swallowing
    passOut         passing out

  Cum
    cum             him cumming outside her mouth
    cumInside       him cumming in her mouth

  Everything else
    suck            him pulling back out
    lick            licking
    touch           him entering her mouth
    splat           wet splats
    grab            grabbing her head, and her hands tapping him (only one file is used)
    rub             handjobs (only one file is used)

Files that still have the game's own names, like sfxGag1.mp3, don't need subfolders. They can go straight into the
voice's folder.

You don't need all of these. Anything you leave out keeps its original sound, so a voice with nothing but gags works
fine.

Want to show an author, or is the voice too loud? Put a text file called voice.cfg in the main folder:

  name = My voice
  author = Your name
  volume = 0.8

All three lines are optional. A volume of 1 is normal, 0.5 is half.


IT DOESN'T SHOW UP?
-------------------

- Sound files have to be inside a voice's folder. Loose ones directly in Mods/Voices are ignored.
- Check the spelling of the subfolders. Capitals and spaces don't matter, but the words do.
- Press "Rescan" or restart the game.
