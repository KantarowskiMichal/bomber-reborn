[33mcommit d1e9ea4d665169e6de330e2d7f3f592b356b94f1[m[33m ([m[1;36mHEAD[m[33m -> [m[1;32mmaster[m[33m)[m
Author: KantarowskiMichal <kantarowskimichal@gmail.com>
Date:   Wed Dec 2 23:06:16 2026 +0000

    Restructure project, restyle game and menus
    
    add unit tests, new sprites for most in game objects, code refactor to fix file structure

[33mcommit 28fa05132a9cafdfa821ddf81c955283140ff327[m[33m ([m[1;31morigin/master[m[33m, [m[1;31morigin/HEAD[m[33m)[m
Author: KantarowskiMichal <kantarowskimichal@gmail.com>
Date:   Mon May 4 22:25:19 2026 +0100

    Add match system, pause, score HUD, and player/bomb updates

[33mcommit f3b26db1343907dc9bb6d9476fdc3ebbe7680764[m
Author: KantarowskiMichal <kantarowskimichal@gmail.com>
Date:   Mon May 4 22:25:16 2026 +0100

    Add menu, settings screen, and persistent settings

[33mcommit 263482a076a91ef1acf528c0b4255aeec2f046e8[m
Author: KantarowskiMichal <kantarowskimichal@gmail.com>
Date:   Mon May 4 22:22:30 2026 +0100

    Add level editor, browser, and preset levels

[33mcommit 26bc2187a951304e2074acbf8c92aacdaaa411d3[m
Author: KantarowskiMichal <kantarowskimichal@gmail.com>
Date:   Mon May 4 22:08:52 2026 +0100

    Add special tile types: conveyor, hole, ice

[33mcommit 34339a3f0d41ba0078ccd05974b7c7093d6fd20b[m
Author: KantarowskiMichal <kantarowskimichal@gmail.com>
Date:   Mon Feb 2 21:39:28 2026 +0000

    Add distinct player shapes and colored bombs
    
    - Replace player ColorRect with Polygon2D shapes (star for P1, triangle for P2)
    - Add shape generators for hexagon and circle for future players
    - Bombs now display in the player's color (darkened by 30%)

[33mcommit 4aec6012145b8eef03adabdfb095e09d143d67f9[m
Author: KantarowskiMichal <kantarowskimichal@gmail.com>
Date:   Mon Feb 2 00:54:02 2026 +0000

    Expand powerup system with new abilities and curses
    
    Powerup system additions:
    - Fire Range (F): Increases bomb explosion range by 1
    - Speed (S): Decreases movement cooldown by 25%
    - Throw (T): Enables bomb throwing mechanic
    - Curse Speed (!S): Temporary extreme speed (10s)
    - Curse Invert (!I): Temporary inverted controls (10s)
    - Curse Bombs (!B): Temporary auto-bomb placement (10s)
    
    Throw powerup mechanics:
    - Bombs fly 4 tiles in player's facing direction
    - Visual rotation (45 degrees) while airborne
    - Bounces over other bombs, stacks when blocked by walls
    - Fuse continues during flight, explodes on landing if expired
    
    Powerup balance changes:
    - Starting bomb range reduced from 2 to 1
    - Updated spawn weights for all 8 powerup types
    - Curses are mutually exclusive (one active at a time)
    
    Added test arena (21x15) with all powerups pre-spawned for testing

[33mcommit b1c1ce9316d16d00673833612949b5023f3955d1[m
Author: MichalKantarowski <kantarowskimichal@gmail.com>
Date:   Sun Feb 1 19:54:18 2026 +0000

    Initial commit: Bomberman-style game in Godot
