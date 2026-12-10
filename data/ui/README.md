# Graphics of the interface

Simple templates of the graphics of the interface, in the colors the interface has now, to be drawn over. `theme.json` tells for each one its file and what it is for.

## Nine-slice images (`slices` in `theme.json`)

Each image is cut into nine parts by its margins (`margins`: left, top, right, bottom, in pixels):

- the four corners are drawn as they are,
- the four edges are stretched along the side of the element,
- the center is stretched over the rest.

So an image of a button 12 pixels wide fits a button of any size. `guides/` has each image 8 times larger, with the lines of the cuts in yellow and the parts tinted: the corners red, the edges blue, the center green. Draw the corners as you like, and the edges and the center so that they can be stretched: e.g. the same column of pixels along a horizontal edge.

An image may be of any size, and its margins changed in `theme.json`, e.g. for a thicker frame. The states of an element are separate images: `button`, `button_hover`, `button_pressed` and `button_disabled`.

## Icons (`icons` in `theme.json`)

Drawn whole, in the middle of their element, e.g. the mark of a checkbox over the box (`checkbox`): `check_mark` when checked, `mixed_mark` when checked for some of the objects only.

## Pixels

The interface is drawn with the nearest pixels, without blurring, at the scale of the interface: at 1 one pixel of an image is one pixel of the screen. A larger window makes the scale larger.
