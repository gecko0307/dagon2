/*
This is free and unencumbered software released into the public domain.

Anyone is free to copy, modify, publish, use, compile, sell, or
distribute this software, either in source code form or as a compiled
binary, for any purpose, commercial or non-commercial, and by any means.

In jurisdictions that recognize copyright laws, the author or authors
of this software dedicate any and all copyright interest in the software
to the public domain. We make this dedication for the benefit of the
public at large and to the detriment of our heirs and successors.
We intend this dedication to be an overt act of relinquishment in 
perpetuity of all present and future rights to this software under
copyright law.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND,
EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF
MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT.
IN NO EVENT SHALL THE AUTHORS BE LIABLE FOR ANY CLAIM, DAMAGES OR
OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE,
ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR
OTHER DEALINGS IN THE SOFTWARE.

For more information, please refer to <https://unlicense.org>
*/
module world;

import dagon;

class TestWorld: World
{
    Game game;

    this(Game game)
    {
        super(game);
        this.game = game;
    }

    override void beforeLoad()
    {
        // Create assets here
    }
    
    override void onLoad(Time t, LoadingStatus status)
    {
        // Do something each frame while assets are loading
    }

    override void afterLoad()
    {
        scene = New!Scene(gpu, this);
        scene.sun.pitch(-45.0f);
        scene.sun.energy = 10.0f;
        scene.ambientEnergy = 0.5f;
        
        // Create entities, materials, initialize game logic
        auto camera = scene.addCamera();
        auto freeview = New!FreeviewController(eventManager, camera);
        freeview.setZoom(5);
        freeview.setRotation(30.0f, -45.0f, 0.0f);
        freeview.translationStiffness = 0.25f;
        freeview.rotationStiffness = 0.25f;
        freeview.zoomStiffness = 0.25f;
        scene.activeCamera = camera;
        
        auto matRed = New!Material(this);
        matRed.baseColor = Color4f(1.0, 0.2, 0.2, 1.0);

        auto eCube = scene.addEntity();
        eCube.drawable = New!ShapeBox(Vector3f(1, 1, 1), gpu, this);
        eCube.material = matRed;
        eCube.position = Vector3f(0, 1, 0);
        eCube.dynamic = true;
        
        auto ePlane = scene.addEntity();
        ePlane.drawable = New!ShapePlane(10, 10, 1, gpu, this);
    }
    
    // Event callbacks:
    override void onUpdate(Time t) { }
    override void onPostUpdate(Time t) { }
    override void onKeyDown(int key) { }
    override void onKeyUp(int key) { }
    override void onTextInput(dchar code) { }
    override void onMouseButtonDown(int button) { }
    override void onMouseButtonUp(int button) { }
    override void onMouseWheel(float x, float y) { }
    override void onGamepadButtonDown(uint deviceIndex, int btn) { }
    override void onGamepadButtonUp(uint deviceIndex, int btn) { }
    override void onGamepadAxisMotion(uint deviceIndex, int axis, float value) { }
    override void onPenMotion(float x, float y, float pressure) {}
    override void onResize(int width, int height) { }
    override void onFocusLoss() { }
    override void onFocusGain() { }
    override void onDropFile(string filename) { }
    override void onKeyboardLayoutChange() { }
    override void onUserEvent(int code, void* payload) { }
    override void onQuit() { }
}
