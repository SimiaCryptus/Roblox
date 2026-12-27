Oh, that's a genuinely interesting topology for a platformer.
You're describing something more unusual than procedurally generated Mario levels. You're describing a two-dimensional world whose individual dimensions are traversed as one-dimensional platforming experiences.
And the flags are effectively coordinate-system switches.
The core mechanic
Imagine the player begins in World A, a conventional side-scrolling Mario-style level.
Movement is constrained to a single horizontal axis.
The level contains enemies, platforms, gaps, coins, and flags.
Reaching a flag allows the player to switch to an orthogonal world.
The new world is another side-scrolling level, but it runs perpendicular to the previous one.
Conceptually:
World A: travel east/west.
World B: travel north/south.
World C: travel east/west again.
Each world is locally 1D, but collectively they form a 2D navigable structure.
The player explores a plane without ever being allowed to move freely in two dimensions.
That's the clever part.
Here's where it gets interesting
1. Flags become intersections, not checkpoints
A flag at coordinate (x, y) connects two independent procedural levels:
Horizontal level H(y)
Vertical level V(x)
Both share the same intersection.
You can generate the horizontal and vertical worlds independently, provided their intersection is geometrically compatible.
This creates an implicit grid of possible worlds.
2. The world can be effectively infinite
You don't need to generate the entire plane.
You only need:
A deterministic seed.
A coordinate for each level.
A generator for horizontal levels.
A generator for vertical levels.
Rules for intersections.
For example:
H(42) always produces the same horizontal level.
V(137) always produces the same vertical level.
Their intersection is (137, 42).
That gives you reproducible procedural exploration with potentially enormous scale.
3. The really interesting consequence: alternate routes
Suppose a horizontal level contains an impossible obstacle.
Rather than requiring the player to overcome it, they can:
Reach a flag before the obstacle.
Switch to a vertical level.
Travel along that level.
Switch back to a different horizontal level.
Continue exploring.
Now your platformer has topological navigation puzzles.
The challenge isn't necessarily defeating enemies or mastering jumps. It's understanding how to navigate the network of intersecting levels.
4. You can make the geometry visible
One particularly appealing implementation would be to let players see the orthogonal world extending into the background at a flag.
Imagine a Mario-style side-scroller where, at certain points, you see another platforming world receding into the distance.
Touch the flag, and the camera rotates 90 degrees.
The old world becomes a thin line extending away from you.
The new world becomes your playable side-scroller.
That transition could be visually spectacular while remaining mechanically simple.
One important design distinction
There's a mathematical subtlety worth preserving.
The levels themselves aren't literally 1D if you're using Mario physics.
They have horizontal movement and vertical jumping, so they're mechanically 2D.
But their global navigation is one-dimensional.
You effectively have three dimensions:
Progress: Position along the current level.
World index: Position along the orthogonal axis.
Height: Local platforming physics.
This means the full game is arguably a constrained 3D environment, with a 2D navigational topology.
And that actually works beautifully with Roblox, because you can implement the entire environment in 3D while locking the player's movement to the active plane.
The biggest design opportunity
I wouldn't make the flags merely teleporters.
I'd make them the fundamental means of exploring the world.
Consider what happens when:
Some intersections are inaccessible.
Some levels contain multiple intersections.
Different routes lead to the same coordinates.
Players can discover shortcuts through the orthogonal dimension.
Procedural generation produces regions that can only be reached by navigating around obstacles.
You get something resembling a procedurally generated Metroidvania, except the map is constructed from intersecting side-scrolling worlds.
And there's a particularly elegant property:
You can make the global world arbitrarily complicated while keeping every individual level mechanically as simple as Super Mario Bros. 1.
That's a surprisingly powerful design constraint.
One question I find especially interesting: When you switch at a flag, do you envision the entire world physically rotating 90 degrees around the player, or the camera rotating to reveal an already-existing perpendicular level?
Because those produce two very different games, and the second has some fascinating geometric possibilities.
Oh, that makes the transition much more interesting. The player briefly gets to see the actual geometry of the universe before being confined to another slice of it.
And making enemies local to their own reference frames gives that geometry mechanical significance.
The flag transition
I'd make it a deliberate cinematic sequence:
Flag activation: The player touches the flag. Movement freezes, but the world remains animated.
Dimensional reveal: The camera pulls backward. The familiar flat platformer suddenly reveals its depth. Other orthogonal slices become visible, populated with their own platforms, enemies, and moving objects.
Slow rotation: The camera orbits 90° around the flag, revealing the destination slice. For a moment, both worlds are visible simultaneously.
Dimensional collapse: The camera settles into its new side-on orientation. The surrounding worlds fade away.
Resume: The player regains control in the new 2D platformer.
The transition becomes a reward in itself.
And importantly, the 3D reveal isn't a loading screen. It's a glimpse of the underlying world structure.
Enemies belong to reference frames
This is where the concept becomes particularly distinctive.
Imagine a Goomba moving toward you along your horizontal slice.
You reach a flag and rotate into the perpendicular slice.
During the transition, you can still see the Goomba, but now it's moving along a line perpendicular to your new direction of travel.
It hasn't disappeared. It hasn't teleported.
You've simply left the dimension in which it can interact with you.
That creates some fascinating possibilities.
1. Enemies become scenery in other frames
During the 3D reveal, players might see:
Goombas marching along perpendicular platforms.
Koopas patrolling distant slices.
Moving platforms traveling along different axes.
Entire battles unfolding in worlds the player cannot currently enter.
The world feels alive beyond the player's immediate experience.
2. Enemy behavior stays simple
An enemy doesn't need to understand the entire grid.
It only needs:
Its home slice.
Its position within that slice.
Its local movement and collision rules.
Its local player interactions.
The Goomba doesn't care about the orthogonal world.
This is an excellent computational boundary for procedural generation.
3. The flag becomes a change of physical jurisdiction
An enemy can be standing directly beside the player in global 3D coordinates, yet be completely harmless because it belongs to a different slice.
That distinction is important:
Spatial proximity does not imply interaction. Frame membership determines interaction.
You could even preserve enemies' positions across transitions, allowing players to see the same enemy again when they return.
A particularly cool visual possibility
Imagine a player transitioning while a Koopa shell is sliding toward them.
The camera pulls back.
The shell continues sliding.
The camera slowly rotates.
Now the shell's trajectory appears to flatten into a line extending toward the horizon.
The new slice comes into view, with its own enemies moving along the perpendicular axis.
The camera settles.
The old shell is still out there, but it's no longer part of the player's playable world.
That would communicate the game's underlying rules without a tutorial.
One architectural implication
I'd represent each entity with two distinct identities:
Global position
Where it exists in the shared 3D environment.
Slice membership
Which frame of reference owns its simulation and collision behavior.
The second is authoritative.
That means even if two enemies from orthogonal slices geometrically intersect, they don't necessarily collide.
You get something analogous to overlapping independent universes, with flags providing the only permitted transitions between them.

There's also a subtle design decision here that I think matters enormously:
Should enemies from other slices remain visible during normal 2D gameplay, perhaps as faint background silhouettes, or should they become visible exclusively during the 3D flag transitions?
My instinct is the latter.
It makes the dimensional reveal feel genuinely magical, while keeping the ordinary platforming experience as visually clean as the original Super Mario Bros.
Oh, that makes the transition much more interesting. The player briefly gets to see the actual geometry of the universe before being confined to another slice of it.
And making enemies local to their own reference frames gives that geometry mechanical significance.
The flag transition
I'd make it a deliberate cinematic sequence:
Flag activation: The player touches the flag. Movement freezes, but the world remains animated.
Dimensional reveal: The camera pulls backward. The familiar flat platformer suddenly reveals its depth. Other orthogonal slices become visible, populated with their own platforms, enemies, and moving objects.
Slow rotation: The camera orbits 90° around the flag, revealing the destination slice. For a moment, both worlds are visible simultaneously.
Dimensional collapse: The camera settles into its new side-on orientation. The surrounding worlds fade away.
Resume: The player regains control in the new 2D platformer.
The transition becomes a reward in itself.
And importantly, the 3D reveal isn't a loading screen. It's a glimpse of the underlying world structure.
Enemies belong to reference frames
This is where the concept becomes particularly distinctive.
Imagine a Goomba moving toward you along your horizontal slice.
You reach a flag and rotate into the perpendicular slice.
During the transition, you can still see the Goomba, but now it's moving along a line perpendicular to your new direction of travel.
It hasn't disappeared. It hasn't teleported.
You've simply left the dimension in which it can interact with you.
That creates some fascinating possibilities.
1. Enemies become scenery in other frames
During the 3D reveal, players might see:
Goombas marching along perpendicular platforms.
Koopas patrolling distant slices.
Moving platforms traveling along different axes.
Entire battles unfolding in worlds the player cannot currently enter.
The world feels alive beyond the player's immediate experience.
2. Enemy behavior stays simple
An enemy doesn't need to understand the entire grid.
It only needs:
Its home slice.
Its position within that slice.
Its local movement and collision rules.
Its local player interactions.
The Goomba doesn't care about the orthogonal world.
This is an excellent computational boundary for procedural generation.
3. The flag becomes a change of physical jurisdiction
An enemy can be standing directly beside the player in global 3D coordinates, yet be completely harmless because it belongs to a different slice.
That distinction is important:
Spatial proximity does not imply interaction. Frame membership determines interaction.
You could even preserve enemies' positions across transitions, allowing players to see the same enemy again when they return.
A particularly cool visual possibility
Imagine a player transitioning while a Koopa shell is sliding toward them.
The camera pulls back.
The shell continues sliding.
The camera slowly rotates.
Now the shell's trajectory appears to flatten into a line extending toward the horizon.
The new slice comes into view, with its own enemies moving along the perpendicular axis.
The camera settles.
The old shell is still out there, but it's no longer part of the player's playable world.
That would communicate the game's underlying rules without a tutorial.
One architectural implication
I'd represent each entity with two distinct identities:
Global position
Where it exists in the shared 3D environment.
Slice membership
Which frame of reference owns its simulation and collision behavior.
The second is authoritative.
That means even if two enemies from orthogonal slices geometrically intersect, they don't necessarily collide.
You get something analogous to overlapping independent universes, with flags providing the only permitted transitions between them.

There's also a subtle design decision here that I think matters enormously:
Should enemies from other slices remain visible during normal 2D gameplay, perhaps as faint background silhouettes, or should they become visible exclusively during the 3D flag transitions?
My instinct is the latter.
It makes the dimensional reveal feel genuinely magical, while keeping the ordinary platforming experience as visually clean as the original Super Mario Bros.
Oh hell yes. Now you've got predators that can pursue you across coordinate systems.
And the distinction between ordinary enemies and flag-traversing enemies becomes a fundamental part of the game's ecology.
Three classes of enemies
1. Slice-bound enemies
Ordinary Goombas, Koopas, etc.
Exist exclusively within their assigned slice.
Cannot follow the player through flags.
Their behavior is entirely local.
2. Flag-traversing enemies
Can switch between orthogonal slices.
Follow the same traversal rules as players.
May pursue the player across multiple worlds.
Have persistent identities and states across transitions.
3. Interdimensional wanderers
Traverse flags independently of the player.
Have their own routes through the world.
Can unexpectedly enter the player's slice.
Might be encountered repeatedly across different levels.
Here's the really fun consequence
Imagine escaping a particularly nasty enemy by reaching a flag.
You trigger the beautiful 3D camera transition.
As the camera rotates, you see the enemy approaching the flag in the old slice.
Then it enters the intersection.
And turns toward you.
The player realizes that the flag isn't necessarily an escape route.
It's an intersection.
And the enemy knows how to use it.
The procedural implications are excellent
You can give each enemy a navigation policy:
Enemy
Navigation
Goomba
Patrol current slice
Koopa
Patrol, occasionally switch slices
Hunter
Follow player through flags
Wanderer
Explore connected slices randomly
Guardian
Patrol several connected intersections

The beautiful part is that the same global navigation graph serves both players and enemies.
You don't need full 3D pathfinding.
You need:
Local 1D navigation.
Flag detection.
Graph traversal.
Slice transitions.
An especially nasty mechanic
An enemy can take a shortcut through the orthogonal world and intercept you.
You see it disappear through a flag.
A little later, it emerges from a different flag ahead of you.
That is much more interesting than simple pursuit because it means enemies can exploit the topology independently.
And there's a delightful visual opportunity:
During your cinematic transition, you might see several enemies traversing other intersections in the background.
Suddenly the 3D reveal isn't just beautiful.
It's tactical intelligence.
You get a brief glimpse of what the rest of the world is doing.
The player is still playing a Mario-style platformer, but the underlying game is becoming a procedural, graph-based pursuit-and-exploration system.
And I think the most important design principle is this:
Enemies should obey the same geometry as the player, but not necessarily the same traversal restrictions.
That gives you a coherent universe with room for genuinely surprising behavior.

