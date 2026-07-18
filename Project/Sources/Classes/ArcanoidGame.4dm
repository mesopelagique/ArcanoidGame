/*
ArcanoidGame — a brick breaker whose ball is played by the FormElementTransition
component (cs.hero), a shared element transition engine.

The trick: between two bounces, a ball travels in a straight line at a constant
speed — which IS a linear tween. So the ball is nothing but a chain of tweens:
ray-cast the next impact point, tween to it, reflect in the .then() callback,
repeat. No per-frame physics integration, and therefore no tunneling: the impact
point is solved exactly instead of being stepped over.

What cs.hero provides here:
- the frame loop (form timer + wall-clock timing, so it never drifts),
- the ball's motion (one linear tween per leg of the trajectory),
- the brick "pop" on destruction (a real tween, easing and all).

What the game adds on its own: collision math (ray vs AABB), input, and state.
The paddle is moved directly from the mouse — 1:1 input, deliberately not a tween.

The form must store the instance in Form.game (the .then() callbacks reach back
through it) and keep the timer armed. See Forms/Arcanoid/method.4dm.
*/

property transition : cs.hero.ElementTransition
property field : Object
property bricks : Collection

property score : Integer
property lives : Integer
property remaining : Integer
property running : Boolean
property launched : Boolean

property radius : Real
property speed : Real  // pixels per millisecond
property dirX : Real
property dirY : Real
property pendingHit : Object

// Tolerance used to reject a collision the ball is already sitting on
property _epsilon : Real:=0.0001

// Mouse button state of the previous frame, to serve on the press rather than
// on every frame the button is held down
property _buttonWasDown : Boolean:=False

/*
Who is steering. The paddle follows the mouse on every frame, so a key press
would be undone before it was ever drawn — the two inputs cannot both be live.
Pressing a key hands control to the keyboard; the mouse takes it back only when
it actually MOVES, not merely by sitting somewhere over the form.
*/
property useMouse : Boolean:=True
property step : Real:=26          // how far one key press slides the paddle
property _lastMouseX : Real:=-99999

Class constructor($transition : cs.hero.ElementTransition)

	This.transition:=$transition

	var $field:=cs.hero.ElementState.new("field")
	This.field:={left: $field.left; top: $field.top; right: $field.right; bottom: $field.bottom}

	This.radius:=cs.hero.ElementState.new("ball").width/2
	This.speed:=0.35

	This.bricks:=This._collectBricks()
	This.reset()

	// MARK:- [Game flow]
	// === === === === === === === === === === === === === === === === === === === === === === === === === ===
Function reset()

	This.transition.stop()

	var $brick : Object

	For each ($brick; This.bricks)

		$brick.alive:=True
		OBJECT SET COORDINATES(*; $brick.name; $brick.left; $brick.top; $brick.right; $brick.bottom)
		OBJECT SET VISIBLE(*; $brick.name; True)

	End for each

	This.score:=0
	This.lives:=3
	This.remaining:=This.bricks.length
	This.running:=True

	This._resetBall()
	This._updateHud()
	This._say("Click to launch")

	// The press that asked for this restart must not also serve the ball: swallow it
	// by pretending the button was already down
	This._buttonWasDown:=True

	// === === === === === === === === === === === === === === === === === === === === === === === === === ===
	// Serves the ball, or restarts after a win / game over. Polled from tick().
Function launch()

	If (Not(This.running))

		This.reset()
		return

	End if

	If (This.launched)

		return

	End if

	OBJECT SET VISIBLE(*; "message"; False)

	// Serve from wherever the paddle is right now, whatever state the ball was left in
	var $paddle:=cs.hero.ElementState.new("paddle")
	This._placeBall(($paddle.left+$paddle.right)/2; $paddle.top-This.radius-1)

	This.launched:=True

	// Upwards, with a slight random tilt
	var $angle : Real:=((Random%60)-30)*(Pi/180)
	This.dirX:=Sin($angle)
	This.dirY:=-Cos($angle)

	This._nextLeg()

	// === === === === === === === === === === === === === === === === === === === === === === === === === ===
	// Called from the On Timer event: the paddle tracks the mouse, 1:1
Function tick()

	var $mouseX; $mouseY : Real
	var $button : Integer
	MOUSE POSITION($mouseX; $mouseY; $button)

	// MOUSE POSITION reports window coordinates; the form has its own system
	var $x : Integer:=Round($mouseX; 0)
	var $y : Integer:=Round($mouseY; 0)
	CONVERT COORDINATES($x; $y; XY Current window; XY Current form)

	// The mouse only takes the paddle back when it has actually moved. Without this
	// test a resting pointer would overwrite every key press on the next frame.
	If (Abs($x-This._lastMouseX)>1)

		This.useMouse:=True
		This._lastMouseX:=$x

	End if

	If (This.useMouse)

		This._placePaddle($x)

	End if

	// Serving is polled here rather than left to the form's On Clicked: the whole
	// play area is covered by static objects, so a click there may never reach the
	// form. The button state comes free with MOUSE POSITION — act on the press edge.
	var $down : Boolean:=($button=1)

	If ($down)

		If (Not(This._buttonWasDown))

			This.launch()

		End if

	End if

	This._buttonWasDown:=$down

	// === === === === === === === === === === === === === === === === === === === === === === === === === ===
/*
Slide the paddle by one step. Called from On After Keystroke — left/right arrows,
and A or Q for left, D for right, which covers QWERTY and AZERTY with the same
two comparisons (AZERTY's Q sits where QWERTY's A does).

The move is direct, not a tween: a paddle wants the position it was asked for,
and key repeat would restart a tween every few tens of milliseconds so it would
never travel the distance it was given.
*/
Function moveBy($dx : Real)

	This.useMouse:=False

	var $paddle:=cs.hero.ElementState.new("paddle")

	This._placePaddle((($paddle.left+$paddle.right)/2)+$dx)

	// === === === === === === === === === === === === === === === === === === === === === === === === === ===
	// Centre the paddle on $cx, kept inside the field — and carry the unserved ball
Function _placePaddle($cx : Real)

	var $paddle:=cs.hero.ElementState.new("paddle")
	var $half : Real:=$paddle.width/2

	$cx:=($cx<(This.field.left+$half)) ? (This.field.left+$half) : $cx
	$cx:=($cx>(This.field.right-$half)) ? (This.field.right-$half) : $cx

	OBJECT SET COORDINATES(*; "paddle"; $cx-$half; $paddle.top; $cx+$half; $paddle.bottom)

	If (Not(This.launched))

		This._placeBall($cx; $paddle.top-This.radius-1)

	End if

	// MARK:- [The ball, as a chain of tweens]
	// === === === === === === === === === === === === === === === === === === === === === === === === === ===
	// Ray-cast the next impact point and tween the ball to it in a straight line
Function _nextLeg()

	var $c:=This._ballCenter()
	var $r : Real:=This.radius
	var $best : Object:=Null
	var $bestT : Real:=1000000
	var $t : Real

	// Walls — the ball centre is bounded by the field inset by its radius
	If (This.dirX<-This._epsilon)

		$t:=((This.field.left+$r)-$c.x)/This.dirX

		If (($t>This._epsilon) && ($t<$bestT))
			$bestT:=$t
			$best:={kind: "wallX"}
		End if

	End if

	If (This.dirX>This._epsilon)

		$t:=((This.field.right-$r)-$c.x)/This.dirX

		If (($t>This._epsilon) && ($t<$bestT))
			$bestT:=$t
			$best:={kind: "wallX"}
		End if

	End if

	If (This.dirY<-This._epsilon)

		$t:=((This.field.top+$r)-$c.y)/This.dirY

		If (($t>This._epsilon) && ($t<$bestT))
			$bestT:=$t
			$best:={kind: "wallY"}
		End if

	End if

	// The paddle moves, so its position cannot be predicted — but it does not need
	// to be: the ball's x when it reaches the paddle's plane is deterministic, so
	// aim at the plane and look at where the paddle actually is on arrival.
	If (This.dirY>This._epsilon)

		var $paddleY : Real:=cs.hero.ElementState.new("paddle").top-$r
		$t:=($paddleY-$c.y)/This.dirY

		If (($t>This._epsilon) && ($t<$bestT))
			$bestT:=$t
			$best:={kind: "paddle"}
		End if

	End if

	// Bricks — inflated by the ball radius, so the ball can be treated as a point
	var $brick : Object

	For each ($brick; This.bricks)

		If ($brick.alive)

			var $hit:=This._rayBox($c.x; $c.y; $brick.left-$r; $brick.top-$r; $brick.right+$r; $brick.bottom+$r)

			If ($hit#Null)

				If ($hit.t<$bestT)

					$bestT:=$hit.t
					$best:={kind: "brick"; brick: $brick; axis: $hit.axis}

				End if

			End if

		End if

	End for each

	If ($best=Null)  // Safety net: nothing ahead (should not happen in a closed field)

		This._resetBall()
		This._say("Click to launch")
		return

	End if

	This.pendingHit:=$best
	This._tweenBallTo($c.x+(This.dirX*$bestT); $c.y+(This.dirY*$bestT); $bestT; Formula(Form.game._onArrive()))

	// === === === === === === === === === === === === === === === === === === === === === === === === === ===
	// The leg is over: reflect, then start the next one
Function _onArrive()

	var $hit:=This.pendingHit

	If ($hit=Null)

		return

	End if

	This.pendingHit:=Null

	Case of

			//______________________________________________________
		: ($hit.kind="wallX")

			This.dirX:=-This.dirX

			//______________________________________________________
		: ($hit.kind="wallY")

			This.dirY:=-This.dirY

			//______________________________________________________
		: ($hit.kind="brick")

			This._destroyBrick($hit.brick)

			If ($hit.axis="x")
				This.dirX:=-This.dirX
			Else
				This.dirY:=-This.dirY
			End if

			If (This.remaining<=0)

				This._win()
				return

			End if

			//______________________________________________________
		: ($hit.kind="paddle")

			If (Not(This._bouncePaddle()))

				This._dropBall()
				return

			End if

			//______________________________________________________
	End case

	This._nextLeg()

	// === === === === === === === === === === === === === === === === === === === === === === === === === ===
	// Ray vs axis-aligned box (slab method). Returns {t; axis} or Null.
Function _rayBox($cx : Real; $cy : Real; $bl : Real; $bt : Real; $br : Real; $bb : Real) : Object

	var $tMin : Real:=-1000000
	var $tMax : Real:=1000000
	var $axis : Text:=""
	var $t1; $t2; $swap : Real

	// X slab
	If (Abs(This.dirX)<This._epsilon)

		If (($cx<$bl) || ($cx>$br))
			return Null
		End if

	Else

		$t1:=($bl-$cx)/This.dirX
		$t2:=($br-$cx)/This.dirX

		If ($t1>$t2)
			$swap:=$t1
			$t1:=$t2
			$t2:=$swap
		End if

		If ($t1>$tMin)
			$tMin:=$t1
			$axis:="x"
		End if

		$tMax:=($t2<$tMax) ? $t2 : $tMax

	End if

	// Y slab
	If (Abs(This.dirY)<This._epsilon)

		If (($cy<$bt) || ($cy>$bb))
			return Null
		End if

	Else

		$t1:=($bt-$cy)/This.dirY
		$t2:=($bb-$cy)/This.dirY

		If ($t1>$t2)
			$swap:=$t1
			$t1:=$t2
			$t2:=$swap
		End if

		If ($t1>$tMin)
			$tMin:=$t1
			$axis:="y"
		End if

		$tMax:=($t2<$tMax) ? $t2 : $tMax

	End if

	// Miss, or the ball is already past/inside the box
	If (($tMax<$tMin) || ($tMin<=This._epsilon))

		return Null

	End if

	return {t: $tMin; axis: $axis}

	// === === === === === === === === === === === === === === === === === === === === === === === === === ===
	// Bounce off the paddle; the impact point sets the outgoing angle. False = missed.
Function _bouncePaddle() : Boolean

	var $paddle:=cs.hero.ElementState.new("paddle")
	var $c:=This._ballCenter()

	If (($c.x<($paddle.left-This.radius)) || ($c.x>($paddle.right+This.radius)))

		return False

	End if

	var $half : Real:=$paddle.width/2
	var $offset : Real:=($c.x-(($paddle.left+$paddle.right)/2))/$half
	$offset:=($offset<-1) ? -1 : (($offset>1) ? 1 : $offset)

	var $angle : Real:=$offset*(60*(Pi/180))  // up to 60° away from vertical
	This.dirX:=Sin($angle)
	This.dirY:=-Cos($angle)

	return True

	// === === === === === === === === === === === === === === === === === === === === === === === === === ===
	// Missed: let the ball fall past the paddle, then take a life
Function _dropBall()

	var $c:=This._ballCenter()
	var $targetY : Real:=This.field.bottom-This.radius
	var $distance : Real:=($targetY-$c.y)/This.dirY

	If ($distance<=This._epsilon)

		This._loseLife()
		return

	End if

	This._tweenBallTo($c.x+(This.dirX*$distance); $targetY; $distance; Formula(Form.game._loseLife()))

	// === === === === === === === === === === === === === === === === === === === === === === === === === ===
	// One leg of the trajectory: a straight line at constant speed — i.e. a linear tween
Function _tweenBallTo($cx : Real; $cy : Real; $distance : Real; $then : 4D.Function)

	var $size : Real:=This.radius*2

	This.transition.animate("ball")\
		.to({left: $cx-This.radius; top: $cy-This.radius; width: $size; height: $size})\
		.duration($distance/This.speed)\
		.easing("linear")\
		.then($then)\
		.start()

	// MARK:- [Bricks, lives & score]
	// === === === === === === === === === === === === === === === === === === === === === === === === === ===
Function _destroyBrick($brick : Object)

	$brick.alive:=False
	This.remaining:=This.remaining-1
	This.score:=This.score+$brick.points
	This._updateHud()

	// The pop: this is what the tween engine is actually meant for
	var $cx : Real:=($brick.left+$brick.right)/2
	var $cy : Real:=($brick.top+$brick.bottom)/2

	This.transition.animate($brick.name)\
		.to({left: $cx-2; top: $cy-2; width: 4; height: 4})\
		.duration(160)\
		.easing("easeOutCubic")\
		.then(Formula(OBJECT SET VISIBLE(*; $1.target; False)))\
		.start()

	// === === === === === === === === === === === === === === === === === === === === === === === === === ===
Function _loseLife()

	This.lives:=This.lives-1
	This._updateHud()

	If (This.lives<=0)

		This.running:=False
		This.launched:=False
		This._say("Game over — click to restart")
		return

	End if

	This._resetBall()
	This._say("Click to launch")

	// === === === === === === === === === === === === === === === === === === === === === === === === === ===
Function _win()

	This.running:=False
	This.launched:=False

	// Jump to the end rather than cut: the last brick's pop is still in flight and
	// its callback is what hides it
	This.transition.stop(True)

	This._say("You win! — click to restart")

	// MARK:- [Ball & display helpers]
	// === === === === === === === === === === === === === === === === === === === === === === === === === ===
Function _resetBall()

	// True: a brick pop may still be in flight — let it finish so it ends up hidden,
	// instead of freezing shrunken and visible on the field
	This.transition.stop(True)
	This.launched:=False

	var $paddle:=cs.hero.ElementState.new("paddle")
	This._placeBall(($paddle.left+$paddle.right)/2; $paddle.top-This.radius-1)

	This.dirX:=0
	This.dirY:=-1

	// === === === === === === === === === === === === === === === === === === === === === === === === === ===
Function _placeBall($cx : Real; $cy : Real)

	var $r : Real:=This.radius
	OBJECT SET COORDINATES(*; "ball"; $cx-$r; $cy-$r; $cx+$r; $cy+$r)

	// === === === === === === === === === === === === === === === === === === === === === === === === === ===
Function _ballCenter() : Object

	var $state:=cs.hero.ElementState.new("ball")

	return {x: ($state.left+$state.right)/2; y: ($state.top+$state.bottom)/2}

	// === === === === === === === === === === === === === === === === === === === === === === === === === ===
	// The form is the source of truth for the layout: bricks are read from it
Function _collectBricks() : Collection

	ARRAY TEXT($names; 0)
	FORM GET OBJECTS($names; Form current page)

	var $bricks : Collection:=[]
	var $i : Integer

	For ($i; 1; Size of array($names))

		var $name : Text:=$names{$i}

		If (Position("brick_"; $name)=1)

			var $state:=cs.hero.ElementState.new($name)
			var $row : Integer:=Num(Split string($name; "_")[1])

			$bricks.push({\
				name: $name; \
				left: $state.left; \
				top: $state.top; \
				right: $state.right; \
				bottom: $state.bottom; \
				points: (6-$row)*10; \
				alive: True\
				})

		End if

	End for

	return $bricks

	// === === === === === === === === === === === === === === === === === === === === === === === === === ===
Function _updateHud()

	OBJECT SET TITLE(*; "score"; "Score: "+String(This.score))
	OBJECT SET TITLE(*; "lives"; "Lives: "+String(This.lives))

	// === === === === === === === === === === === === === === === === === === === === === === === === === ===
Function _say($message : Text)

	OBJECT SET TITLE(*; "message"; $message)
	OBJECT SET VISIBLE(*; "message"; True)
