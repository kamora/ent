// Parses the OBJ test files of fixtures/obj/ (written by obj_files.mjs) with the pinned three.js r187 OBJLoader in
// Node and writes what it returns to fixtures/values/obj_loader.json: the group's material libraries, and each child's
// kind and name, its geometry's attributes (exact float32 values, NaN as "NaN") and groups, and its materials (kind,
// name, flat shading, vertex colors, points' size), each numbered by its first appearance in the file so a shared
// material shows as one; plus the warnings the loader logs. packages/ent/test/loaders/obj_loader_test.dart parses the
// same files with the Dart port and compares.
//
// Usage: node tool/reference/js/obj_loader.mjs

import { readFileSync, writeFileSync } from 'node:fs';
import { execSync } from 'node:child_process';
import { register } from 'node:module';
import { format } from 'node:util';

import { number } from './lib/codec.mjs';

const here = new URL( '.', import.meta.url );
const core = new URL( '../../../third_party/three.js/src/Three.Core.js', here ).href;
const git = ( args ) => execSync( 'git ' + args, { cwd: new URL( '../../../third_party/three.js/', here ) } ).toString().trim();
const pin = { tag: git( 'describe --tags --exact-match' ), commit: git( 'rev-parse HEAD' ) };

if ( pin.tag !== 'r187' ) {

	throw new Error( 'three.js checkout is ' + pin.tag + ', fixtures require r187' );

}

// The addons import the bare specifier 'three'; resolve it to the core build of the pinned source.
const hook = `export async function resolve( specifier, context, next ) {
	if ( specifier === 'three' ) {
		return { url: ${JSON.stringify( core )}, shortCircuit: true };
	}
	return next( specifier, context );
}`;
register( 'data:text/javascript,' + encodeURIComponent( hook ) );

const { OBJLoader } = await import( '../../../third_party/three.js/examples/jsm/loaders/OBJLoader.js' );

// The warnings, as a console prints them.
let warnings = [];
console.warn = ( ...args ) => warnings.push( format( ...args ) );

const files = {};

for ( const file of [ 'cube.obj', 'ngon.obj', 'groups.obj', 'smooth.obj', 'colors.obj', 'lines.obj', 'points.obj', 'cloud.obj', 'messy.obj', 'empty.obj' ] ) {

	warnings = [];
	const group = new OBJLoader().parse( readFileSync( new URL( '../../../fixtures/obj/' + file, here ), 'utf8' ) );
	const seen = [];

	const material = ( m ) => {

		if ( ! seen.includes( m ) ) seen.push( m );

		return {
			id: seen.indexOf( m ),
			type: m.type,
			name: m.name,
			flatShading: m.flatShading ?? null,
			vertexColors: m.vertexColors,
			...( m.isPointsMaterial ? { size: m.size, sizeAttenuation: m.sizeAttenuation } : {} ),
		};

	};

	files[ file ] = {
		type: group.type,
		materialLibraries: group.materialLibraries,
		children: group.children.map( ( child ) => ( {
			type: child.type,
			name: child.name,
			attributes: Object.fromEntries( Object.entries( child.geometry.attributes ).map( ( [ name, attribute ] ) => [
				name,
				{ itemSize: attribute.itemSize, array: Array.from( attribute.array, number ) },
			] ) ),
			groups: child.geometry.groups.map( ( g ) => [ g.start, g.count, g.materialIndex ] ),
			materials: ( Array.isArray( child.material ) ? child.material : [ child.material ] ).map( material ),
			multiple: Array.isArray( child.material ),
		} ) ),
		warnings,
	};

}

writeFileSync(
	new URL( '../../../fixtures/values/obj_loader.json', here ),
	JSON.stringify( { three: pin, files }, null, '\t' ) + '\n'
);
