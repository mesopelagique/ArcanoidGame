//%attributes = {"shared":true}
// Open the game. Move the paddle with the mouse, click to serve.
#DECLARE

var $window : Integer
$window:=Open form window("Arcanoid"; Plain form window; Horizontally centered; Vertically centered)
DIALOG("Arcanoid")
CLOSE WINDOW($window)
