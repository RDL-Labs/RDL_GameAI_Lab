// Standalone static preview. Rebuild the same stage as the exporter on demand.
(()=>{
  try{
    const plan=villageLayout(JSON.parse(document.body.dataset.plan));
    const renderer=new THREE.WebGLRenderer({antialias:true});
    const stage=createVillageStage(THREE,renderer,null,null,plan);
    const camera=new THREE.OrthographicCamera(-1,1,1,-1,.1,120);
    const tilt=.94;
    for(const p of stage.people)p.root.visible=p.shadow.visible=false;
    stage.landscape(0,false,null,tilt);
    stage.updateProps(0);
    camera.position.set(0,50*Math.sin(tilt)+1,50*Math.cos(tilt));
    camera.lookAt(0,1,0);
    document.body.appendChild(renderer.domElement);
    function paint(){
      const aspect=innerWidth/Math.max(1,innerHeight);
      const span=Math.max(...Object.values(stage.kit.sites).flatMap(([x,z])=>
        [Math.abs(x)+3,aspect*(Math.abs(z)*Math.sin(tilt)+4)]));
      camera.left=-span;camera.right=span;camera.top=span/aspect;camera.bottom=-camera.top;
      camera.updateProjectionMatrix();
      renderer.setPixelRatio(Math.min(devicePixelRatio,2));
      renderer.setSize(innerWidth,innerHeight);
      renderer.render(stage.scene,camera);
    }
    paint();addEventListener('resize',paint);
  }catch(error){
    document.body.textContent='3D表示を開始できません。WebGLの設定を確認してください。';
    throw error;
  }
})();
