// The ball is a chain of linear tweens driven by the cs.hero transition engine

Case of

		//______________________________________________________
	: (Form event code=On Load)

		Form.transition:=cs.hero.ElementTransition.new()
		Form.game:=cs.ArcanoidGame.new(Form.transition)

		// On After Keystroke only fires for an enterable object that has the focus.
		// InputZone is that object — without this line the keyboard does nothing.
		Form.keyboard:=""
		GOTO OBJECT(*; "InputZone")

		SET TIMER(1)

		//______________________________________________________
	: (Form event code=On Timer)

		Form.transition.onTimer()
		Form.game.tick()

		// The engine releases the timer once no tween is left running (SET TIMER(0)),
		// but a game loop must keep ticking: the paddle still has to follow the mouse
		// while the ball waits to be served. So re-arm it on every frame.
		SET TIMER(1)

		//______________________________________________________
	: (Form event code=On After Keystroke)

		// Arrows, plus A/Q for left and D for right: AZERTY's Q sits where QWERTY's
		// A does, so those two comparisons cover both layouts.
		var $key : Text:=Lowercase(Keystroke)

		Case of

				//______________________________________________________
			: (Character code(Keystroke)=Left arrow key) | ($key="a") | ($key="q")

				Form.game.moveBy(-Form.game.step)

				//______________________________________________________
			: (Character code(Keystroke)=Right arrow key) | ($key="d")

				Form.game.moveBy(Form.game.step)

				//______________________________________________________
			: ($key=" ")

				Form.game.launch()

				//______________________________________________________
		End case

		//______________________________________________________
	: (Form event code=On Clicked)

		// Only a fallback: the play area is covered by static objects, so this event
		// may never fire. tick() polls the mouse button and is the real trigger.
		Form.game.launch()

		//______________________________________________________
	: (Form event code=On Unload)

		SET TIMER(0)

		//______________________________________________________
End case
