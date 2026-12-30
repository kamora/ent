// Writes the small OBJ test files in fixtures/obj/, written here line by line (no downloads, no three.js): each
// covers part of the format, and running this again reproduces them.
//
// Usage: node tool/reference/js/obj_files.mjs
//
// - cube.obj: a named cube of six quads with uvs and normals, one material, and a material library.
// - ngon.obj: a pentagon fanned into triangles and a triangle by negative indices, neither with normals or uvs, so
//   the loader computes face normals and leaves the uvs out.
// - groups.obj: o and g objects; a usemtl switch inside an object (two geometry groups); a material inherited by
//   the next object, then overridden; a tail usemtl with no faces after it; an object without faces; and faces
//   with uvs on some and not others (placeholder uvs).
// - smooth.obj: s off, s 1 and a bare s, which turn flat shading off and on for the materials they follow.
// - colors.obj: vertices with colors (v x y z r g b), read as sRGB, faces of colored vertices and one of plain ones.
// - lines.obj: l polylines with and without uv indices.
// - points.obj: p statements, colored and plain vertices.
// - cloud.obj: vertices alone, which the loader reads as one point cloud; all colored but the last, whose color the
//   reference reads as undefined.
// - messy.obj: CRLF line ends, a line continuation, indented lines, comments, a usemap and an unknown line (both
//   warned about), a null character line, v//vn faces, a number with trailing letters, a vertex missing its z, and
//   faces with a zero index, an index past the end and an empty face.
// - empty.obj: comments only.

import { mkdirSync, writeFileSync } from 'node:fs';

const out = new URL( '../../../fixtures/obj/', import.meta.url );
mkdirSync( out, { recursive: true } );

const write = ( name, lines, end = '\n' ) => writeFileSync( new URL( name, out ), lines.join( end ) + end );

write( 'cube.obj', [
	'# A unit cube.',
	'mtllib cube.mtl',
	'o Cube',
	'v -0.5 -0.5 0.5', 'v 0.5 -0.5 0.5', 'v 0.5 0.5 0.5', 'v -0.5 0.5 0.5',
	'v -0.5 -0.5 -0.5', 'v 0.5 -0.5 -0.5', 'v 0.5 0.5 -0.5', 'v -0.5 0.5 -0.5',
	'vt 0 0', 'vt 1 0', 'vt 1 1', 'vt 0 1',
	'vn 0 0 1', 'vn 0 0 -1', 'vn 1 0 0', 'vn -1 0 0', 'vn 0 1 0', 'vn 0 -1 0',
	'usemtl Wood',
	'f 1/1/1 2/2/1 3/3/1 4/4/1',
	'f 6/1/2 5/2/2 8/3/2 7/4/2',
	'f 2/1/3 6/2/3 7/3/3 3/4/3',
	'f 5/1/4 1/2/4 4/3/4 8/4/4',
	'f 4/1/5 3/2/5 7/3/5 8/4/5',
	'f 5/1/6 6/2/6 2/3/6 1/4/6',
] );

write( 'ngon.obj', [
	'v 0 0 0', 'v 2 0 0', 'v 3 1.5 0', 'v 1 3 0', 'v -1 1.5 0',
	'f 1 2 3 4 5',
	'v 0 0 1', 'v 1 0 1', 'v 0 1 1',
	'f -3 -2 -1',
] );

write( 'groups.obj', [
	'v 0 0 0', 'v 1 0 0', 'v 1 1 0', 'v 0 1 0',
	'vt 0 0', 'vt 1 0', 'vt 1 1',
	'o First',
	'usemtl Red',
	'f 1/1 2/2 3/3',
	'usemtl Blue',
	'f 1 3 4',
	'f 2 3 4',
	'g Second',
	'f 1 2 4',
	'g Third',
	'usemtl Green',
	'f 2 3 4',
	'usemtl Unused',
	'o Empty',
	'o Last',
	'f 1 2 3',
] );

write( 'smooth.obj', [
	'v 0 0 0', 'v 1 0 0', 'v 1 1 0', 'v 0 1 0',
	'o Faceted',
	'usemtl Stone',
	's off',
	'f 1 2 3',
	'o Rounded',
	'usemtl Stone',
	's 1',
	'f 1 3 4',
	'o Bare',
	'usemtl Clay',
	's 0',
	'f 2 3 4',
	's',
	'usemtl Glaze',
	'f 1 2 4',
] );

write( 'colors.obj', [
	'v 0 0 0 1 0 0', 'v 1 0 0 0 1 0', 'v 1 1 0 0 0 1', 'v 0 1 0 0.5 0.5 0.5',
	'v 2 0 0', 'v 3 0 0', 'v 3 1 0',
	'o Painted',
	'f 1 2 3 4',
	'o Plain',
	'f 5 6 7',
] );

write( 'lines.obj', [
	'v 0 0 0', 'v 1 0 0', 'v 1 1 0', 'v 0 1 0',
	'vt 0 0', 'vt 0.5 0', 'vt 1 0', 'vt 1 1',
	'o Path',
	'l 1/1 2/2 3/3 4/4',
	'o Edge',
	'l 1 3',
	'o Lonely',
	'l 2',
] );

write( 'points.obj', [
	'v 0 0 0 1 1 0', 'v 1 0 0 0 1 1', 'v 0 1 0',
	'o Stars',
	'p 1 2 3',
	'p -1',
] );

write( 'cloud.obj', [
	'v 0 0 0 1 0 0', 'v 1 0 0 0 1 0', 'v 0 1 0 0 0 1', 'v 1 1 1 1 1 1', 'v 2 2 2',
] );

write( 'messy.obj', [
	'# Comments, odd spacing and broken data.',
	'   v 0 0 0',
	'v 1 \\',
	'0 0',
	'v 1 1 0',
	'v 0.5abc 2 3',
	'v 4 5',
	'\tvn 0 0 1',
	'usemap old.png',
	'o   Messy   Name  ',
	'f 1//1 2//1 3//1',
	'f 1 0 2',
	'f 1 2 9',
	'f',
	'x unknown statement',
	'\0',
	'f 2 3 4',
], '\r\n' );

write( 'empty.obj', [
	'# Nothing but comments.',
	'#',
] );
