// Exports test scenes with the pinned three.js r187 GLTFExporter in Node and writes, per case, the scene it exported
// and what came out, to fixtures/values/gltf_exporter.json. Each scene is built here, written with toJSON and read
// back with ObjectLoader before it is exported, so the Dart test, which reads the same JSON with the Dart port's
// ObjectLoader, exports exactly the same objects. Properties ObjectLoader does not read (an object's pivot,
// textures with their images, material values written only with a map) are listed per case as `after` and set on both
// sides after loading.
// packages/ent/test/exporters/gltf_exporter_test.dart exports the same scenes with the Dart port and compares.
//
// Usage: node tool/reference/js/gltf_exporter.mjs
//
// A case's output is the glTF JSON, its buffer as the data URI the exporter writes, or for `binary` the GLB split
// into its header, its JSON chunk (parsed) and its binary chunk (base64). The warnings the exporter printed are kept
// in order. There is no DOM: FileReader, which the exporter reads its Blobs with, is a stand-in over Blob.arrayBuffer().
// Math.random is a seeded generator, so the uuids in the scenes, and the file, are the same on every run.

import { readFileSync, writeFileSync } from 'node:fs';
import { execSync } from 'node:child_process';
import { register } from 'node:module';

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

// A seeded Math.random (mulberry32), before three.js makes any uuid.
let seed = 0x9e3779b9;

Math.random = () => {

	seed = ( seed + 0x6d2b79f5 ) | 0;
	let t = Math.imul( seed ^ ( seed >>> 15 ), 1 | seed );
	t = ( t + Math.imul( t ^ ( t >>> 7 ), 61 | t ) ) ^ t;
	return ( ( t ^ ( t >>> 14 ) ) >>> 0 ) / 4294967296;

};

const THREE = await import( core );
const { GLTFExporter } = await import( '../../../third_party/three.js/examples/jsm/exporters/GLTFExporter.js' );
const { GLTFLoader } = await import( '../../../third_party/three.js/examples/jsm/loaders/GLTFLoader.js' );

// FileLoader, which GLTFLoader reads the file's data URI buffers with, reports progress with the DOM's ProgressEvent.
globalThis.ProgressEvent = class ProgressEvent extends Event {

	constructor( type, init = {} ) {

		super( type );
		Object.assign( this, init );

	}

};

// The 2D canvas the exporter draws images on, the same stand-in the Dart test's ImageCanvas is: drawImage scales
// by the nearest pixel (the source pixel under each target pixel's centre) and honours a vertical flip, putImageData
// copies at the top left ignoring the transform and cutting what lies outside, and an encoded image is "RAW": the
// width and height as little-endian 32-bit numbers, then the RGBA bytes. So the comparison covers what the exporter
// does with pixels, not an image codec. Images are FakeImages: a size and RGBA pixels.
class FakeImage {

	constructor( width, height, pixels ) {

		this.width = width;
		this.height = height;
		this.pixels = Uint8ClampedArray.from( pixels );

	}

}

class FakeCanvas {

	constructor() {

		this._width = 0;
		this._height = 0;
		this.pixels = new Uint8ClampedArray( 0 );

	}

	get width() {

		return this._width;

	}

	set width( value ) {

		this._width = value;
		this.pixels = new Uint8ClampedArray( this._width * this._height * 4 );

	}

	get height() {

		return this._height;

	}

	set height( value ) {

		this._height = value;
		this.pixels = new Uint8ClampedArray( this._width * this._height * 4 );

	}

	getContext() {

		const canvas = this;
		let flip = false;

		return {

			fillStyle: '#000000',

			translate() {},

			scale( x, y ) {

				if ( y < 0 ) flip = ! flip;

			},

			fillRect( x, y, w, h ) {

				const v = parseInt( this.fillStyle.slice( 1 ), 16 );

				for ( let i = 0; i < canvas.pixels.length; i += 4 ) {

					canvas.pixels.set( [ v >> 16 & 255, v >> 8 & 255, v & 255, 255 ], i );

				}

			},

			getImageData( x, y, w, h ) {

				return { data: Uint8ClampedArray.from( canvas.pixels ), width: w, height: h };

			},

			putImageData( imageData ) {

				for ( let y = 0; y < Math.min( imageData.height, canvas.height ); y ++ ) {

					for ( let x = 0; x < Math.min( imageData.width, canvas.width ); x ++ ) {

						for ( let c = 0; c < 4; c ++ ) {

							canvas.pixels[ ( y * canvas.width + x ) * 4 + c ] = imageData.data[ ( y * imageData.width + x ) * 4 + c ];

						}

					}

				}

			},

			drawImage( image, dx, dy, w, h ) {

				const source = image.pixels;

				for ( let y = 0; y < h; y ++ ) {

					const sy = Math.floor( ( y + 0.5 ) * image.height / h );
					const ty = flip ? h - 1 - y : y;

					for ( let x = 0; x < w; x ++ ) {

						const sx = Math.floor( ( x + 0.5 ) * image.width / w );

						for ( let c = 0; c < 4; c ++ ) {

							canvas.pixels[ ( ty * canvas.width + x ) * 4 + c ] = source[ ( sy * image.width + sx ) * 4 + c ];

						}

					}

				}

			},

		};

	}

	raw() {

		const bytes = new Uint8Array( 8 + this.pixels.length );
		new DataView( bytes.buffer ).setUint32( 0, this.width, true );
		new DataView( bytes.buffer ).setUint32( 4, this.height, true );
		bytes.set( this.pixels, 8 );
		return bytes;

	}

	toBlob( callback, type ) {

		callback( new Blob( [ this.raw() ], { type } ) );

	}

	toDataURL( type ) {

		return 'data:' + type + ';base64,' + Buffer.from( this.raw() ).toString( 'base64' );

	}

}

globalThis.HTMLImageElement = FakeImage;
globalThis.HTMLCanvasElement = FakeCanvas;
globalThis.ImageData = class ImageData {

	constructor( data, width, height ) {

		this.data = data;
		this.width = width;
		this.height = height;

	}

};
globalThis.document = { createElement: () => new FakeCanvas(), createElementNS: () => new FakeCanvas() };

globalThis.FileReader = class FileReader {

	readAsArrayBuffer( blob ) {

		blob.arrayBuffer().then( ( buffer ) => {

			this.result = buffer;
			this.onloadend();

		} );

	}

	readAsDataURL( blob ) {

		blob.arrayBuffer().then( ( buffer ) => {

			this.result = 'data:' + ( blob.type || 'application/octet-stream' ) + ';base64,' + Buffer.from( buffer ).toString( 'base64' );
			this.onloadend();

		} );

	}

};

// The scenes. Each returns the object to export: a Scene, or an array of objects for processObjectsAsync.

function standard( parameters ) {

	return new THREE.MeshStandardMaterial( parameters );

}

const scenes = {

	// A hierarchy with transforms, names and user data, an invisible branch, shared geometry and materials, cameras.
	hierarchy() {

		const scene = new THREE.Scene();
		scene.name = 'Hierarchy';
		scene.userData = { level: 3, tags: [ 'a', 'b' ] };

		const box = new THREE.BoxGeometry( 1, 2, 3 );
		const red = standard( { color: 0xff0000, metalness: 0.25, roughness: 0.75, name: 'Red' } );
		const glow = standard( { color: 0x336699, emissive: 0x112233, transparent: true, opacity: 0.5, side: THREE.DoubleSide } );

		const group = new THREE.Group();
		group.name = 'Group';
		group.position.set( 1, 2, 3 );
		group.rotation.set( 0.1, 0.2, 0.3 );
		group.scale.set( 2, 2, 2 );
		group.userData = { kind: 'group' };
		scene.add( group );

		const first = new THREE.Mesh( box, red );
		first.name = 'First';
		first.position.set( -1, 0, 0 );
		group.add( first );

		const second = new THREE.Mesh( box, red );
		second.name = 'Second';
		second.position.set( 1, 0, 0 );
		group.add( second );

		const third = new THREE.Mesh( new THREE.SphereGeometry( 0.5, 8, 6 ), glow );
		third.position.set( 0, 3, 0 );
		third.quaternion.setFromEuler( new THREE.Euler( 0.5, 0, -0.25 ) );
		scene.add( third );

		const hidden = new THREE.Group();
		hidden.name = 'Hidden';
		hidden.visible = false;
		hidden.add( new THREE.Mesh( box, glow ) );
		scene.add( hidden );

		const masked = new THREE.Mesh( new THREE.PlaneGeometry( 2, 2 ), standard( { alphaTest: 0.4, name: 'Masked' } ) );
		masked.name = 'Masked';
		scene.add( masked );

		const camera = new THREE.PerspectiveCamera( 60, 1.5, 0.1, 500 );
		camera.name = 'Eye';
		camera.position.set( 0, 2, 10 );
		scene.add( camera );

		const ortho = new THREE.OrthographicCamera( -4, 4, 3, -3, -1, 0 );
		scene.add( ortho );

		return scene;

	},

	// Materials the exporter maps less directly: unlit, Lambert and Phong, wireframe, and a physical one with
	// extensions.
	materials() {

		const scene = new THREE.Scene();
		const plane = new THREE.PlaneGeometry( 1, 1 );
		const add = ( name, material ) => {

			const mesh = new THREE.Mesh( plane, material );
			mesh.name = name;
			scene.add( mesh );

		};

		add( 'Basic', new THREE.MeshBasicMaterial( { color: 0x00ff00 } ) );
		add( 'Lambert', new THREE.MeshLambertMaterial( { color: 0x0000ff, emissive: 0x220000 } ) );
		add( 'Phong', new THREE.MeshPhongMaterial( { color: 0x808080 } ) );
		add( 'Wireframe', standard( { wireframe: true } ) );
		add( 'Bright', standard( { emissive: 0xffffff, emissiveIntensity: 4 } ) );
		add( 'Bump', standard( { bumpScale: 2 } ) );
		add( 'Physical', new THREE.MeshPhysicalMaterial( {
			clearcoat: 0.5, clearcoatRoughness: 0.2,
			dispersion: 0.3,
			iridescence: 0.4, iridescenceIOR: 1.4, iridescenceThicknessRange: [ 120, 380 ],
			transmission: 0.6, thickness: 0.7, attenuationDistance: 2, attenuationColor: 0x8899aa,
			ior: 1.33,
			specularIntensity: 0.8, specularColor: 0xffeedd,
			sheen: 0.9, sheenRoughness: 0.3, sheenColor: 0x445566,
			anisotropy: 0.5, anisotropyRotation: 0.25,
		} ) );
		add( 'Plain physical', new THREE.MeshPhysicalMaterial() );

		return scene;

	},

	// Several materials on one geometry, indexed and not, and a mesh whose materials have no groups.
	groups() {

		const scene = new THREE.Scene();
		const materials = [ standard( { color: 0xff0000 } ), standard( { color: 0x00ff00 } ), standard( { color: 0x0000ff } ) ];

		const indexed = new THREE.BoxGeometry( 1, 1, 1 );
		const boxes = new THREE.Mesh( indexed, [ ...materials, ...materials ] );
		boxes.name = 'Indexed';
		scene.add( boxes );

		const loose = new THREE.BufferGeometry();
		loose.setAttribute( 'position', new THREE.Float32BufferAttribute( [ 0, 0, 0, 1, 0, 0, 0, 1, 0, 1, 1, 0, 2, 1, 0, 1, 2, 0 ], 3 ) );
		loose.addGroup( 0, 3, 1 );
		loose.addGroup( 3, 3, 2 );
		const triangles = new THREE.Mesh( loose, materials );
		triangles.name = 'Loose';
		scene.add( triangles );

		const ungrouped = new THREE.BufferGeometry();
		ungrouped.setAttribute( 'position', new THREE.Float32BufferAttribute( [ 0, 0, 0, 1, 0, 0, 0, 1, 0 ], 3 ) );
		const none = new THREE.Mesh( ungrouped, materials );
		none.name = 'No groups';
		scene.add( none );

		const drawn = new THREE.BufferGeometry().copy( new THREE.BoxGeometry( 1, 1, 1 ) );
		drawn.clearGroups();
		drawn.addGroup( 6, 12, 0 );
		const partial = new THREE.Mesh( drawn, [ materials[ 0 ] ] );
		partial.name = 'Partial';
		scene.add( partial );

		return scene;

	},

	// Lines and points, and their materials.
	lines() {

		const scene = new THREE.Scene();
		const geometry = new THREE.BufferGeometry();
		geometry.setAttribute( 'position', new THREE.Float32BufferAttribute( [ 0, 0, 0, 1, 0, 0, 1, 1, 0, 0, 1, 1 ], 3 ) );
		geometry.setAttribute( 'color', new THREE.Float32BufferAttribute( [ 1, 0, 0, 0, 1, 0, 0, 0, 1, 1, 1, 0 ], 3 ) );
		const line = new THREE.LineBasicMaterial( { color: 0xffaa00 } );

		for ( const [ name, Kind ] of [ [ 'Line', THREE.Line ], [ 'Segments', THREE.LineSegments ], [ 'Loop', THREE.LineLoop ] ] ) {

			const object = new Kind( geometry, line );
			object.name = name;
			scene.add( object );

		}

		const points = new THREE.Points( geometry, new THREE.PointsMaterial( { size: 4, vertexColors: true } ) );
		points.name = 'Points';
		scene.add( points );

		return scene;

	},

	// Attribute types: custom attributes, integer and normalized arrays, unnormalized normals, a draw range-free
	// empty geometry.
	attributes() {

		const scene = new THREE.Scene();
		const geometry = new THREE.BufferGeometry();
		geometry.setAttribute( 'position', new THREE.Int16BufferAttribute( [ 0, 0, 0, 100, 0, 0, 0, 100, 0, 100, 100, 0 ], 3 ) );
		geometry.setAttribute( 'normal', new THREE.Float32BufferAttribute( [ 0, 0, 2, 0, 0, 1, 0, 0, 0, 1, 1, 0 ], 3 ) );
		geometry.setAttribute( 'uv', new THREE.Uint16BufferAttribute( [ 0, 0, 65535, 0, 0, 65535, 65535, 65535 ], 2, true ) );
		geometry.setAttribute( 'uv1', new THREE.Float32BufferAttribute( [ 0, 0, 0.5, 0, 0, 0.5, 0.5, 0.5 ], 2 ) );
		geometry.setAttribute( 'color', new THREE.Uint8BufferAttribute( [ 255, 0, 0, 255, 0, 255, 0, 255, 0, 0, 255, 128, 10, 20, 30, 40 ], 4, true ) );
		geometry.setAttribute( 'weight', new THREE.Float32BufferAttribute( [ 0.1, 0.2, 0.3, 0.4 ], 1 ) );
		geometry.setAttribute( '_id', new THREE.Uint32BufferAttribute( [ 7, 8, 9, 10 ], 1 ) );
		geometry.setAttribute( 'tangent', new THREE.Int32BufferAttribute( [ 1, 0, 0, 1, 1, 0, 0, 1, 1, 0, 0, 1, 1, 0, 0, 1 ], 4 ) );
		geometry.setIndex( new THREE.Uint32BufferAttribute( [ 0, 1, 2, 2, 1, 3 ], 1 ) );
		geometry.userData = { source: 'attributes' };

		const mesh = new THREE.Mesh( geometry, standard() );
		mesh.name = 'Typed';
		scene.add( mesh );

		const empty = new THREE.Mesh( new THREE.BufferGeometry(), standard() );
		empty.name = 'Empty';
		scene.add( empty );

		const byte = new THREE.BufferGeometry();
		byte.setAttribute( 'position', new THREE.Int8BufferAttribute( [ 0, 0, 0, 127, 0, 0, 0, 127, 0 ], 3, true ) );
		const quantized = new THREE.Mesh( byte, standard() );
		quantized.name = 'Quantized';
		scene.add( quantized );

		return scene;

	},

	// Textured materials: maps with transforms and samplers, a shared texture, a data texture, merged metalness and
	// roughness, normal maps turned by their scale with and without tangents, occlusion, and the physical maps.
	// The textures are attached after loading (`after.maps`), as ObjectLoader cannot read these images.
	textured() {

		const scene = new THREE.Scene();
		const plane = new THREE.BufferGeometry().copy( new THREE.PlaneGeometry( 1, 1 ) );
		const tangent = new THREE.BufferGeometry().copy( new THREE.PlaneGeometry( 1, 1 ) );
		tangent.computeTangents();
		const add = ( name, material, geometry = plane ) => {

			const mesh = new THREE.Mesh( geometry, material );
			mesh.name = name;
			scene.add( mesh );

		};

		add( 'Base', standard( { emissive: 0x101010 } ) );
		add( 'Shared', standard() );
		add( 'Metal', standard() );
		add( 'Same', standard() );
		add( 'Normal', standard() );
		add( 'Tangent', standard(), tangent );
		add( 'Physical', new THREE.MeshPhysicalMaterial( {
			clearcoat: 1, sheen: 1, anisotropy: 1, iridescence: 1, transmission: 1, specularIntensity: 0.5, attenuationDistance: 3,
		} ) );
		add( 'Data', new THREE.MeshBasicMaterial() );

		return scene;

	},

	// Lights, a pivot, and objects without a scene (processObjectsAsync).
	lights() {

		const scene = new THREE.Scene();

		const sun = new THREE.DirectionalLight( 0xffeeaa, 3 );
		sun.name = 'Sun';
		sun.position.set( 5, 10, 2 );
		scene.add( sun );

		const lamp = new THREE.PointLight( 0xff8800, 2, 12, 2 );
		lamp.position.set( 0, 3, 0 );
		scene.add( lamp );

		const spot = new THREE.SpotLight( 0xffffff, 5, 0, Math.PI / 5, 0.25, 1 );
		spot.name = 'Spot';
		scene.add( spot );
		spot.add( spot.target );
		spot.target.position.set( 0, 0, -1 );

		const ambient = new THREE.AmbientLight( 0x404040 );
		scene.add( ambient );

		const turned = new THREE.Mesh( new THREE.BoxGeometry( 1, 1, 1 ), standard() );
		turned.name = 'Turned';
		turned.position.set( 2, 0, 0 );
		turned.rotation.set( 0, 0.5, 0 );
		scene.add( turned );

		return scene;

	},

	// Animation clips on the scene (written with it, so ObjectLoader reads them back): position, rotation and stepped
	// scale tracks, tracks the exporter cannot write, per-target morph tracks it merges, a smooth morph track, a track
	// on all targets at once, and an unnamed clip with user data.
	animated() {

		const scene = new THREE.Scene();

		const mover = new THREE.Mesh( new THREE.BoxGeometry( 1, 1, 1 ), standard() );
		mover.name = 'Mover';
		scene.add( mover );

		const geometry = new THREE.BufferGeometry();
		geometry.setAttribute( 'position', new THREE.Float32BufferAttribute( [ 0, 0, 0, 1, 0, 0, 0, 1, 0 ], 3 ) );
		geometry.setAttribute( 'normal', new THREE.Float32BufferAttribute( [ 0, 0, 1, 0, 0, 1, 0, 0, 1 ], 3 ) );
		const target = ( name, values ) => {

			const attribute = new THREE.Float32BufferAttribute( values, 3 );
			attribute.name = name;
			return attribute;

		};

		geometry.morphAttributes.position = [
			target( 'smile', [ 0, 0, 0, 0.5, 0, 0, 0, 0.5, 0 ] ),
			target( 'frown', [ 0, -0.5, 0, 0, 0, 0, 0, 0, 0 ] ),
			target( 'blink', [ 0, 0, 0.25, 0, 0, 0.25, 0, 0, 0.25 ] ),
		];
		geometry.morphAttributes.normal = [
			target( 'smile', [ 0, 0, 0, 0, 0.1, 0, 0, 0, 0 ] ),
			target( 'frown', [ 0, 0, 0, 0, 0, 0, 0.1, 0, 0 ] ),
			target( 'blink', [ 0.1, 0, 0, 0, 0, 0, 0, 0, 0 ] ),
		];
		geometry.morphTargetsRelative = true;
		const face = new THREE.Mesh( geometry, standard() );
		face.name = 'Face';
		face.updateMorphTargets();
		face.morphTargetInfluences[ 0 ] = 0.25;
		scene.add( face );

		scene.animations = [
			new THREE.AnimationClip( 'Move', 2, [
				new THREE.VectorKeyframeTrack( 'Mover.position', [ 0, 1, 2 ], [ 0, 0, 0, 1, 2, 3, 0, 0, 1 ] ),
				new THREE.QuaternionKeyframeTrack( 'Mover.quaternion', [ 0, 2 ], [ 0, 0, 0, 1, 0, 0.6, 0, 0.8 ] ),
				new THREE.VectorKeyframeTrack( 'Mover.scale', [ 0, 1 ], [ 1, 1, 1, 2, 2, 2 ], THREE.InterpolateDiscrete ),
				new THREE.VectorKeyframeTrack( 'Ghost.position', [ 0, 1 ], [ 0, 0, 0, 1, 1, 1 ] ),
				new THREE.NumberKeyframeTrack( 'Mover.material.opacity', [ 0, 1 ], [ 1, 0 ] ),
			] ),
			new THREE.AnimationClip( 'Faces', 1.5, [
				new THREE.NumberKeyframeTrack( 'Face.morphTargetInfluences[smile]', [ 0, 1 ], [ 0, 1 ] ),
				new THREE.NumberKeyframeTrack( 'Face.morphTargetInfluences[frown]', [ 0.5, 1, 1.5 ], [ 1, 0.5, 0 ] ),
				new THREE.NumberKeyframeTrack( 'Face.morphTargetInfluences[blink]', [ 0.25, 1.25 ], [ 0, 1 ], THREE.InterpolateSmooth ),
			] ),
			new THREE.AnimationClip( 'All', 1, [
				new THREE.NumberKeyframeTrack( 'Face.morphTargetInfluences', [ 0, 1 ], [ 0, 0, 0, 1, 0.5, 0.25 ] ),
			] ),
			new THREE.AnimationClip( '', 1, [
				new THREE.VectorKeyframeTrack( 'Mover.position', [ 0, 1 ], [ 0, 0, 0, 0, 1, 0 ] ),
			] ),
		];
		scene.animations[ 3 ].userData = { loop: true };

		return scene;

	},

	// A skinned mesh with three bones and a bind matrix of its own, a mesh without a skin, and a clip turning a bone
	// by its name and through the mesh's bones.
	skinned() {

		const scene = new THREE.Scene();
		const geometry = new THREE.BufferGeometry().copy( new THREE.BoxGeometry( 1, 2, 1, 1, 2, 1 ) );
		const count = geometry.attributes.position.count;
		const indices = [];
		const weights = [];

		for ( let i = 0; i < count; i ++ ) {

			const y = geometry.attributes.position.getY( i );
			indices.push( y < 0 ? 0 : 1, y > 0 ? 2 : 1, 0, 0 );
			weights.push( 0.75, 0.25, 0, 0 );

		}

		geometry.setAttribute( 'skinIndex', new THREE.Uint16BufferAttribute( indices, 4 ) );
		geometry.setAttribute( 'skinWeight', new THREE.Float32BufferAttribute( weights, 4 ) );

		const mesh = new THREE.SkinnedMesh( geometry, standard() );
		mesh.name = 'Skin';
		mesh.position.set( 1, 0.5, 0 );
		scene.add( mesh );

		const root = new THREE.Bone();
		root.name = 'Root';
		root.position.set( 0, -1, 0 );
		const arm = new THREE.Bone();
		arm.name = 'Arm';
		arm.position.set( 0, 1, 0 );
		const hand = new THREE.Bone();
		hand.name = 'Hand';
		hand.position.set( 0, 1, 0 );
		hand.rotation.set( 0, 0, 0.3 );
		root.add( arm );
		arm.add( hand );
		mesh.add( root );
		mesh.bind( new THREE.Skeleton( [ root, arm, hand ] ) );

		const box = new THREE.Mesh( new THREE.BoxGeometry( 1, 1, 1 ), standard() );
		box.name = 'Box';
		scene.add( box );

		scene.animations = [
			new THREE.AnimationClip( 'Wave', 1, [
				new THREE.QuaternionKeyframeTrack( 'Arm.quaternion', [ 0, 1 ], [ 0, 0, 0, 1, 0, 0, 0.6, 0.8 ] ),
				new THREE.VectorKeyframeTrack( 'Skin.bones[Hand].position', [ 0, 1 ], [ 0, 1, 0, 0, 1.5, 0 ] ),
				new THREE.VectorKeyframeTrack( 'Box.bones[Hand].position', [ 0, 1 ], [ 0, 1, 0, 0, 1.5, 0 ] ),
			] ),
		];

		return scene;

	},

	// Instanced meshes, with and without instance colours, and custom glTF extensions kept in user data, on an object
	// and on a material.
	extended() {

		const scene = new THREE.Scene();
		const box = new THREE.BoxGeometry( 1, 1, 1 );
		const matrix = new THREE.Matrix4();

		const crowd = new THREE.InstancedMesh( box, standard(), 3 );
		crowd.name = 'Crowd';

		for ( let i = 0; i < 3; i ++ ) {

			matrix.compose(
				new THREE.Vector3( i * 2, i, -i ),
				new THREE.Quaternion().setFromEuler( new THREE.Euler( 0.1 * i, 0.3 * i, 0 ) ),
				new THREE.Vector3( 1 + i, 1, 1 - 0.25 * i ),
			);
			crowd.setMatrixAt( i, matrix );

		}

		scene.add( crowd );

		const painted = new THREE.InstancedMesh( box, standard(), 2 );
		painted.name = 'Painted';
		painted.setMatrixAt( 1, matrix.makeTranslation( 0, 3, 0 ) );
		painted.setColorAt( 0, new THREE.Color( 1, 0.5, 0 ) );
		painted.setColorAt( 1, new THREE.Color( 0, 0.25, 1 ) );
		scene.add( painted );

		const custom = new THREE.Mesh( box, standard( { name: 'Shiny' } ) );
		custom.name = 'Custom';
		custom.userData = { note: 'kept', gltfExtensions: { EXT_custom: { level: 2 } } };
		custom.material.userData = { gltfExtensions: { EXT_shine: { amount: 0.5 } } };
		scene.add( custom );

		return scene;

	},

};

// The images and textures of the textured cases, built the same way on both sides after loading.
const checker = [];

for ( let i = 0; i < 16; i ++ ) checker.push( ( i * 37 ) % 256, ( i * 91 + 7 ) % 256, ( i * 53 + 11 ) % 256, i % 3 === 0 ? 128 : 255 );

const gradient = [];

for ( let i = 0; i < 8; i ++ ) gradient.push( i * 30, 255 - i * 30, ( i * 70 ) % 256, 255 );

const texturing = {
	images: {
		checker: { width: 4, height: 4, pixels: checker },
		gradient: { width: 4, height: 2, pixels: gradient },
		pixels: { width: 3, height: 2, data: [ 255, 0, 0, 255, 0, 255, 0, 255, 0, 0, 255, 255, 9, 99, 199, 50, 1, 2, 3, 4, 250, 240, 230, 220 ] },
	},
	textures: {
		base: { image: 'checker', name: 'Base map', offset: [ 0.25, 0 ], repeat: [ 2, 2 ], rotation: 0.5, wrapS: THREE.RepeatWrapping, magFilter: THREE.NearestFilter },
		webp: { image: 'gradient', mimeType: 'image/webp', flipY: false },
		metal: { image: 'checker', colorSpace: THREE.SRGBColorSpace },
		rough: { image: 'gradient' },
		normal: { image: 'checker' },
		ao: { image: 'gradient', channel: 1 },
		clear: { image: 'gradient', minFilter: THREE.LinearFilter, wrapT: THREE.MirroredRepeatWrapping },
		data: { image: 'pixels' },
	},
	maps: [
		{ object: 'Base', slot: 'map', texture: 'base' },
		{ object: 'Base', slot: 'emissiveMap', texture: 'webp' },
		{ object: 'Shared', slot: 'map', texture: 'base' },
		{ object: 'Metal', slot: 'metalnessMap', texture: 'metal' },
		{ object: 'Metal', slot: 'roughnessMap', texture: 'rough' },
		{ object: 'Metal', slot: 'aoMap', texture: 'ao' },
		{ object: 'Same', slot: 'metalnessMap', texture: 'rough' },
		{ object: 'Same', slot: 'roughnessMap', texture: 'rough' },
		{ object: 'Normal', slot: 'normalMap', texture: 'normal' },
		{ object: 'Tangent', slot: 'normalMap', texture: 'normal' },
		{ object: 'Physical', slot: 'clearcoatMap', texture: 'clear' },
		{ object: 'Physical', slot: 'clearcoatRoughnessMap', texture: 'rough' },
		{ object: 'Physical', slot: 'clearcoatNormalMap', texture: 'normal' },
		{ object: 'Physical', slot: 'sheenColorMap', texture: 'clear' },
		{ object: 'Physical', slot: 'sheenRoughnessMap', texture: 'rough' },
		{ object: 'Physical', slot: 'anisotropyMap', texture: 'clear' },
		{ object: 'Physical', slot: 'iridescenceMap', texture: 'clear' },
		{ object: 'Physical', slot: 'iridescenceThicknessMap', texture: 'rough' },
		{ object: 'Physical', slot: 'transmissionMap', texture: 'clear' },
		{ object: 'Physical', slot: 'thicknessMap', texture: 'rough' },
		{ object: 'Physical', slot: 'specularIntensityMap', texture: 'clear' },
		{ object: 'Physical', slot: 'specularColorMap', texture: 'rough' },
		{ object: 'Physical', slot: 'bumpMap', texture: 'data' },
		{ object: 'Data', slot: 'map', texture: 'data' },
	],
	materials: [
		{ object: 'Metal', values: { aoMapIntensity: 0.5 } },
		{ object: 'Normal', values: { normalScale: [ -1, 1 ] } },
		{ object: 'Tangent', values: { normalScale: [ 2, 2 ] } },
		{ object: 'Physical', values: { clearcoatNormalScale: [ 0.5, 0.5 ] } },
	],
};

// Attaches the images, textures and material values of [after] to [scene].
function texture( scene, after ) {

	const images = {};

	for ( const [ name, spec ] of Object.entries( after.images ?? {} ) ) {

		images[ name ] = spec.data ? spec : new FakeImage( spec.width, spec.height, spec.pixels );

	}

	const textures = {};

	for ( const [ name, spec ] of Object.entries( after.textures ?? {} ) ) {

		const image = images[ spec.image ];
		const map = image.data
			? new THREE.DataTexture( new Uint8Array( image.data ), image.width, image.height )
			: new THREE.Texture( image );

		if ( spec.name !== undefined ) map.name = spec.name;
		if ( spec.flipY !== undefined ) map.flipY = spec.flipY;
		if ( spec.colorSpace !== undefined ) map.colorSpace = spec.colorSpace;
		if ( spec.offset !== undefined ) map.offset.fromArray( spec.offset );
		if ( spec.repeat !== undefined ) map.repeat.fromArray( spec.repeat );
		if ( spec.rotation !== undefined ) map.rotation = spec.rotation;
		if ( spec.wrapS !== undefined ) map.wrapS = spec.wrapS;
		if ( spec.wrapT !== undefined ) map.wrapT = spec.wrapT;
		if ( spec.magFilter !== undefined ) map.magFilter = spec.magFilter;
		if ( spec.minFilter !== undefined ) map.minFilter = spec.minFilter;
		if ( spec.channel !== undefined ) map.channel = spec.channel;
		if ( spec.mimeType !== undefined ) map.userData.mimeType = spec.mimeType;
		textures[ name ] = map;

	}

	for ( const { object, slot, texture } of after.maps ?? [] ) {

		scene.getObjectByName( object ).material[ slot ] = textures[ texture ];

	}

	for ( const { object, values } of after.materials ?? [] ) {

		const material = scene.getObjectByName( object ).material;

		for ( const [ key, value ] of Object.entries( values ) ) {

			if ( Array.isArray( value ) ) {

				material[ key ].fromArray( value );

			} else {

				material[ key ] = value;

			}

		}

	}

}

// The cases: a scene with exporter options, and what is set after loading. `animations` names the clips passed as the
// `animations` option, taken from the scene's own (for `objects`, one list per object; `*` for all of them). A `file`
// case exports a file of fixtures/gltf/ as GLTFLoader loads it, with its clips.
const cases = [
	{ name: 'hierarchy', scene: 'hierarchy', options: {} },
	{ name: 'hierarchy trs', scene: 'hierarchy', options: { trs: true } },
	{ name: 'hierarchy all', scene: 'hierarchy', options: { onlyVisible: false, copyright: '© the test' } },
	{ name: 'hierarchy binary', scene: 'hierarchy', options: { binary: true } },
	{ name: 'materials', scene: 'materials', options: {} },
	{ name: 'groups', scene: 'groups', options: {} },
	{ name: 'lines', scene: 'lines', options: {} },
	{ name: 'attributes', scene: 'attributes', options: {} },
	{ name: 'attributes binary', scene: 'attributes', options: { binary: true } },
	{ name: 'lights', scene: 'lights', options: {}, after: { pivot: { Turned: [ 0.5, 0, 0.5 ] } } },
	{ name: 'objects', scene: 'lights', options: {}, objects: [ 'Turned', 'Sun' ] },
	{ name: 'objects trs', scene: 'hierarchy', options: { trs: true }, objects: [ 'Group', 'Masked' ] },
	{ name: 'textured', scene: 'textured', options: {}, after: texturing },
	{ name: 'textured binary', scene: 'textured', options: { binary: true }, after: texturing },
	{ name: 'textured small', scene: 'textured', options: { maxTextureSize: 2 }, after: texturing },
	{ name: 'animated', scene: 'animated', options: {}, animations: [ 'Move', 'Faces', 'All', '' ] },
	{ name: 'animated binary', scene: 'animated', options: { binary: true }, animations: [ 'Move', 'Faces' ] },
	{ name: 'skinned', scene: 'skinned', options: {}, animations: [ 'Wave' ] },
	{ name: 'objects animated', scene: 'animated', options: {}, objects: [ 'Mover', 'Face' ], animations: [ [ 'Move' ], [ 'Faces' ] ] },
	{ name: 'loaded skinned', file: 'skinned.gltf', options: {}, animations: '*' },
	{ name: 'extended', scene: 'extended', options: {} },
	{ name: 'extended custom', scene: 'extended', options: { includeCustomExtensions: true } },
	{ name: 'extended binary', scene: 'extended', options: { binary: true, includeCustomExtensions: true } },
	{ name: 'plugin', scene: 'hierarchy', options: {}, plugin: true },
];

// The plugin of `plugin` cases, written the same way in the Dart test: it marks every named node with an extension,
// every mesh and material with extras, and records the hooks it was called with in the root's extras.
class Marker {

	constructor( writer ) {

		this.writer = writer;
		this.name = 'EXT_marker';
		this.calls = [];

	}

	beforeParse( input ) {

		this.calls.push( 'before ' + input.length );

	}

	writeNode( object, nodeDef ) {

		this.calls.push( 'node ' + object.name );

		if ( object.name === '' ) return;

		nodeDef.extensions = nodeDef.extensions || {};
		nodeDef.extensions[ this.name ] = { name: object.name };
		this.writer.extensionsUsed[ this.name ] = true;

	}

	writeMesh( mesh, meshDef ) {

		this.calls.push( 'mesh ' + mesh.name );
		meshDef.extras = { ...meshDef.extras, marked: true };

	}

	async writeMaterialAsync( material, materialDef ) {

		this.calls.push( 'material ' + material.name );
		materialDef.extras = { ...materialDef.extras, type: material.type };

	}

	afterParse( input ) {

		this.calls.push( 'after ' + input.length );
		this.writer.json.extras = { calls: this.calls };

	}

}

const warnings = [];
const warn = console.warn;

// A warning as a console prints it: each `%s` of the message filled with the next argument, then the rest, a string as
// it is and anything else as `<Type>`.
console.warn = ( message, ...args ) => {

	const text = typeof message === 'string' ? message.replace( /%s/g, () => args.length > 0 ? String( args.shift() ) : '%s' ) : message;
	warnings.push( [ text, ...args ].map( ( a ) => typeof a === 'string' ? a : '<' + ( a?.constructor?.name ?? typeof a ) + '>' ).join( ' ' ) );

};

const loader = new THREE.ObjectLoader();
const written = {};
const output = { tag: pin.tag, commit: pin.commit, scenes: {}, cases: [] };

for ( const spec of cases ) {

	let scene;
	let clips;

	if ( spec.file ) {

		const bytes = readFileSync( new URL( '../../../fixtures/gltf/' + spec.file, here ) );
		const gltf = await new GLTFLoader().parseAsync( bytes.buffer.slice( bytes.byteOffset, bytes.byteOffset + bytes.length ), '' );
		scene = gltf.scene;
		clips = gltf.animations;

	} else {

		if ( written[ spec.scene ] === undefined ) {

			written[ spec.scene ] = scenes[ spec.scene ]().toJSON();
			output.scenes[ spec.scene ] = written[ spec.scene ];

		}

		scene = loader.parse( JSON.parse( JSON.stringify( written[ spec.scene ] ) ) );
		clips = scene.animations;

	}

	for ( const [ name, pivot ] of Object.entries( spec.after?.pivot ?? {} ) ) {

		scene.getObjectByName( name ).pivot = new THREE.Vector3().fromArray( pivot );

	}

	texture( scene, spec.after ?? {} );

	const clip = ( name ) => clips.find( ( c ) => c.name === name );
	const options = { ...spec.options };

	if ( spec.animations === '*' ) {

		options.animations = clips;

	} else if ( spec.animations ) {

		options.animations = spec.animations.map( ( a ) => Array.isArray( a ) ? a.map( clip ) : clip( a ) );

	}

	const input = spec.objects ? spec.objects.map( ( name ) => scene.getObjectByName( name ) ) : scene;
	warnings.length = 0;
	const exporter = new GLTFExporter();

	if ( spec.plugin ) exporter.register( ( writer ) => new Marker( writer ) );

	const result = await exporter.parseAsync( input, options );
	const entry = { name: spec.name, scene: spec.scene, options: spec.options, warnings: [ ...warnings ] };

	if ( spec.file ) entry.file = spec.file;
	if ( spec.animations ) entry.animations = spec.animations;
	if ( spec.plugin ) entry.plugin = true;

	if ( spec.after ) entry.after = spec.after;
	if ( spec.objects ) entry.objects = spec.objects;

	if ( result instanceof ArrayBuffer ) {

		const view = new DataView( result );
		const jsonLength = view.getUint32( 12, true );
		const binary = 20 + jsonLength;
		entry.glb = {
			header: [ view.getUint32( 0, true ), view.getUint32( 4, true ), view.getUint32( 8, true ) ],
			jsonChunk: [ jsonLength, view.getUint32( 16, true ) ],
			json: JSON.parse( new TextDecoder().decode( new Uint8Array( result, 20, jsonLength ) ) ),
			binChunk: [ view.getUint32( binary, true ), view.getUint32( binary + 4, true ) ],
			bin: Buffer.from( result, binary + 8, view.getUint32( binary, true ) ).toString( 'base64' ),
		};

	} else {

		entry.json = result;

	}

	output.cases.push( entry );

}

console.warn = warn;

const file = new URL( '../../../fixtures/values/gltf_exporter.json', here );
writeFileSync( file, JSON.stringify( output, null, '\t' ) + '\n' );
console.log( 'wrote ' + output.cases.length + ' cases to fixtures/values/gltf_exporter.json' );
