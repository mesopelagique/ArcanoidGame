// The ball is a chain of linear tweens driven by the cs.hero transition engine

Case of

		//______________________________________________________
	: (Form event code=On Load)

		Form.transition:=cs.hero.ElementTransition.new()
		Form.game:=cs.ArcanoidGame.new(Form.transition)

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
	: (Form event code=On Clicked)

		// Only a fallback: the play area is covered by static objects, so this event
		// may never fire. tick() polls the mouse button and is the real trigger.
		Form.game.launch()

		//______________________________________________________
	: (Form event code=On Unload)

		SET TIMER(0)

		//______________________________________________________
End case
