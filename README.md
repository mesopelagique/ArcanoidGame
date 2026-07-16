# ArcanoidGame

**A brick breaker for 4D — whose ball is played by an animation engine, not a physics loop.**

Built on [FormElementTransition](https://github.com/mesopelagique/FormElementTransition) (`cs.hero`), a shared element transition component.

<p align="center"><img src="Project/Sources/Forms/Arcanoid/form.png" width="480" alt="The Arcanoid game form" /></p>

## Play

Open the project — `On Startup` runs the `PLAY_GAME` method. Move the paddle with the **mouse**, **click** to serve. Clear the 40 bricks before you run out of your 3 lives.

## Why it exists

Because of a coincidence worth showing: **between two bounces, a ball travels in a straight line at a constant speed — which is exactly a linear tween.**

So the ball is not simulated frame by frame. It is a *chain of tweens*: ray-cast the next impact point, tween to it with `easing("linear")`, reflect in the `.then()` callback, repeat.

```4d
This.transition.animate("ball")\
	.to({left: $cx-This.radius; top: $cy-This.radius; width: $size; height: $size})\
	.duration($distance/This.speed)\
	.easing("linear")\
	.then(Formula(Form.game._onArrive()))\
	.start()
```

Two consequences that are not just elegant, but *better*:

* **No tunneling.** The classic per-frame physics bug — a fast ball stepping straight over a thin brick between two frames — cannot happen: the impact point is solved exactly rather than stepped over.
* **No drift.** The engine times its tweens against `Milliseconds`, not a frame counter. If a frame is late, the ball simply takes a bigger step.

The moving paddle looks like it should break the prediction, but it does not: the ball's **x** when it reaches the paddle's plane is deterministic (the paddle does not influence x). So the ball aims at the plane, and the game looks at where the paddle actually is *on arrival*.

## What comes from the component, and what does not

|Concern|Handled by|
|---|---|
| Frame loop, wall-clock timing | `cs.hero.ElementTransition` (`SET TIMER` / `onTimer()`) |
| Ball motion | One `cs.hero.ElementAnimation` per leg of the trajectory |
| Brick "pop" on destruction | A tween — `easeOutCubic` shrink, hidden in the `.then()` |
| Reading & writing object geometry | `cs.hero.ElementState` |
| Collision maths (ray vs AABB), input, score/lives | `cs.ArcanoidGame` |

The **paddle is moved directly** with `OBJECT SET COORDINATES` from the mouse — deliberately not a tween: a paddle wants 1:1 input, and re-starting a tween on every frame would restart it from its current position each time and never advance.

Serving is **polled** inside `tick()` rather than left to the form's `On Clicked`: the whole play area is covered by static objects, so a click there may never reach the form. The button state comes free with `MOUSE POSITION`, and the serve triggers on the press *edge* — otherwise holding the button would re-serve on every frame.

## Form contract

The `Arcanoid` form must:

1. store the instance in **`Form.game`** — the `.then()` callbacks reach back through it;
2. keep the timer armed. The engine calls `SET TIMER(0)` once no tween is left running, but a game loop must keep ticking (the paddle still follows the mouse while the ball waits to be served), so the form re-arms it every frame:

```4d
: (Form event code=On Timer)
	Form.transition.onTimer()
	Form.game.tick()
	SET TIMER(1)  // the engine stops the timer when idle; a game loop must not stop
```

The form is also the **source of truth for the layout**: bricks are discovered with `FORM GET OBJECTS` by their `brick_<row>_<col>` name, and their geometry, the field bounds and the ball radius are all read from the form with `ElementState`. Move things around in the form editor and the game follows.

## `cs.ArcanoidGame`

|Properties|Description|Type|
|:----------|:-----------|:-----------|
|**.score** / **.lives** / **.remaining**| Current game state | `Integer` |
|**.running**| `False` once won or game over — the next click restarts | `Boolean` |
|**.launched**| `False` while the ball rests on the paddle | `Boolean` |
|**.speed**| Ball speed, in **pixels per millisecond** (default `0.35`) | `Real` |
|**.dirX** / **.dirY**| Current direction — always a unit vector | `Real` |
|**.bricks**| The bricks read from the form: `{name; left; top; right; bottom; points; alive}` | `Collection` |

| Functions | Action |
|:-------- |:------ |
|.**reset** () | Restores every brick, score and lives, and serves a new ball |
|.**launch** () | Serves the ball, or restarts after a win / game over. Polled by `tick()` |
|.**tick** () | Moves the paddle to the mouse and serves on a click. Call on `On Timer` |

Everything else is internal: `_nextLeg()` / `_onArrive()` drive the tween chain, `_rayBox()` is the ray vs axis-aligned box test (slab method, bricks inflated by the ball radius so the ball can be treated as a point).

## Dependency

The component is declared in [`Project/Sources/dependencies.json`](Project/Sources/dependencies.json):

```json
{
	"dependencies": {
		"FormElementTransition": {
			"github": "mesopelagique/FormElementTransition",
			"version": "latest"
		}
	}
}
```

To work against a **local checkout** instead of the published release, drop an `environment4d.json` next to the package folder — it overrides the path declared above and is git-ignored:

```json
{
	"dependencies": {
		"FormElementTransition": "../FormElementTransition"
	}
}
```

## Known quirk

A perfectly centred paddle returns the ball straight up, forever — a degenerate vertical orbit. Real Arkanoid has it too; the player moves.
