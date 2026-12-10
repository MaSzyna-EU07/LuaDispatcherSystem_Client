# Graphics of the interface

Simple templates of the graphics of the interface, in the colors the interface has now, to be drawn over. `theme.json` tells for each one its file and what it is for.

## Nine-slice images (`slices` in `theme.json`)

Each image is cut into nine parts by its margins (`margins`: left, top, right, bottom, in pixels):

- the four corners are drawn as they are,
- the four edges are stretched along the side of the element,
- the center is stretched over the rest.

So an image of a button 12 pixels wide fits a button of any size. Draw the corners as you like, and the edges and the center so that they can be stretched: e.g. the same column of pixels along a horizontal edge.

An image may be of any size, and its margins changed in `theme.json`, e.g. for a thicker frame. The states of an element are separate images: `button`, `button_hover`, `button_pressed` and `button_disabled`. An image of a state which is not there is taken from the basic one, e.g. `checkbox_hover` and `checkbox_disabled`, which the templates do not have, from `checkbox`.

## Icons (`icons` in `theme.json`)

Drawn whole, in the middle of their element, e.g. the mark of a checkbox over the box (`checkbox`): `check_mark` when checked, `mixed_mark` when checked for some of the objects only.

## Colors (`colors` in `theme.json`, optional)

The colors of the texts (`text`, `textDisabled`), of the frame of the element with the focus (`focus`), of the selected text (`selection`), of the screen dimmed behind a dialog (`dim`), and of the elements without their images, by the names of the slices, e.g. `"panel": "#333333"` or `"panel": [0.2, 0.2, 0.2]`. An element whose image is missing is drawn with its color, so the theme works without any image.

## Pixels

The images are drawn with the nearest pixels, without blurring, at the whole part of the scale of the interface: at the scales 1 and 1.25 one pixel of an image is one pixel of the screen, at 2 and 2.5 two. A larger window makes the scale larger.

## Drawing

Ctrl+F5 in the client reads the theme and its images again, so a change can be seen without starting the client again. What cannot be read is written to the log of the client.
