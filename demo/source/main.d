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

module main;

import dagon;
import gscript;

class TestWorld: World
{
    MyGame game;
    OBJAsset aSuzanne;
    Entity eSuzanne;

    this(MyGame game)
    {
        super(game);
        this.game = game;
    }
    
    override void beforeLoad()
    {
        aSuzanne = assetManager.create!OBJAsset("data/suzanne.obj");
    }
    
    override void onLoad(Time t, LoadingStatus status)
    {
    }
    
    override void afterLoad()
    {
        scene = New!Scene(gpu, this);
        scene.sun.pitch(-45.0f);
        scene.sun.energy = 0.0f; //10.0f;
        scene.ambientEnergy = 0.0f;
        
        auto light = scene.addLight(LightType.AreaSphere);
        light.color = Color4f(0.2f, 0.5f, 1.0f, 1.0f);
        light.position = Vector3f(0.0f, 3.0f, -2.0f);
        light.pitch(-45.0f);
        light.spotOuterCutoff = 30.0f;
        light.spotInnerCutoff = 10.0f;
        light.volumeRadius = 7.0f;
        light.radius = 0.2f;
        light.energy = 30.0f;
        light.shadowEnabled = true;
        //light.shadowMap.resize(512); // Quality/performance tradeoff
        
        auto light2 = scene.addLight(LightType.AreaSphere);
        light2.color = Color4f(1.0f, 0.5f, 0.2f, 1.0f);
        light2.position = Vector3f(2.0f, 3.0f, 3.0f);
        light2.pitch(-45.0f);
        light2.spotOuterCutoff = 30.0f;
        light2.spotInnerCutoff = 10.0f;
        light2.volumeRadius = 7.0f;
        light2.radius = 0.2f;
        light2.energy = 30.0f;
        light2.shadowEnabled = true;
        
        auto camera = scene.addCamera();
        auto freeview = New!FreeviewController(eventManager, camera);
        freeview.setZoom(5);
        freeview.setRotation(30.0f, -45.0f, 0.0f);
        freeview.translationStiffness = 0.25f;
        freeview.rotationStiffness = 0.25f;
        freeview.zoomStiffness = 0.25f;
        scene.activeCamera = camera;
        
        auto matSuzanne = New!Material(this);
        matSuzanne.baseColor = Color4f(1.0f, 0.2f, 0.2f, 1.0f);
        matSuzanne.roughness = 0.5f;

        eSuzanne = scene.addEntity();
        eSuzanne.drawable = aSuzanne.mesh;
        eSuzanne.material = matSuzanne;
        eSuzanne.position = Vector3f(0.0f, 1.0f, 0.0f);
        eSuzanne.dynamic = true;
        
        auto ePlane = scene.addEntity();
        ePlane.drawable = New!ShapePlane(10, 10, 1, gpu, this);
        
        GsObject* player = game.createGlobalScriptObject("player");
        gsObjSet(player, "name", gsString("John Doe"));
        GScript script = game.compileScript("scripts/test.gs");
        game.runScript(script);
        game.triggerScriptEvent(player, "init");
        script.free();
    }
    
    override void onUpdate(Time t)
    {
        if (eventManager.keyPressed[KEY_LEFT]) eSuzanne.strafe(2.0f * t.delta);
        if (eventManager.keyPressed[KEY_RIGHT]) eSuzanne.strafe(-2.0f * t.delta);
        if (eventManager.keyPressed[KEY_UP]) eSuzanne.move(-2.0f * t.delta);
        if (eventManager.keyPressed[KEY_DOWN]) eSuzanne.move(2.0f * t.delta);
    }
    
    override void onPostUpdate(Time t) { }
    
    override void onKeyDown(int key)
    {
        //game.triggerScriptEvent("onKeyDown", gsNumber(key));
    }
    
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

class MyGame: Game
{
    this(uint w, uint h, bool fullscreen, string title, string[] args)
    {
        super(w, h, fullscreen, title, args);
        TestWorld testWorld = New!TestWorld(this);
        testWorld.activate();
    }
}

void main(string[] args)
{
    MyGame game = New!MyGame(1280, 720, false, "Dagon Demo", args);
    game.run();
    Delete(game);
    logDebug("Leaked memory: ", allocatedMemory, " byte(s)");
}
