let width=1280,height=720
let duration=17.8
let fps=30
let renderAtlas=try Atlas(resource:URL(fileURLWithPath:CommandLine.arguments[1]))
let context=CGContext(data:nil,width:width,height:height,bitsPerComponent:8,bytesPerRow:width*4,
    space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
let graphics=NSGraphicsContext(cgContext:context,flipped:false)
NSGraphicsContext.current=graphics
let marker=MarkerView(frame:CGRect(x:0,y:0,width:36,height:36))
let petView=PetView(renderAtlas)
petView.frame=CGRect(x:0,y:0,width:84*256/192,height:84*208/192)
func color(_ r: CGFloat,_ g: CGFloat,_ b: CGFloat,_ a: CGFloat=1) -> NSColor { NSColor(srgbRed:r,green:g,blue:b,alpha:a) }
let ink=color(0.18,0.19,0.30),muted=color(0.39,0.42,0.52),violet=color(0.37,0.29,0.68)
func fill(_ r:CGRect,_ c:NSColor) { c.setFill();r.fill() }
func rounded(_ r:CGRect,_ rad:CGFloat,_ c:NSColor,_ stroke:NSColor?=nil) {
    let path=NSBezierPath(roundedRect:r,xRadius:rad,yRadius:rad);c.setFill();path.fill()
    if let stroke { stroke.setStroke();path.lineWidth=1;path.stroke() }
}
func label(_ s:String,_ x:CGFloat,_ y:CGFloat,_ size:CGFloat,_ c:NSColor,_ weight:NSFont.Weight = .regular) {
    let font=NSFont.systemFont(ofSize:size,weight:weight)
    (s as NSString).draw(at:.init(x:x,y:y),withAttributes:[.font:font,.foregroundColor:c])
}
func line(_ a:CGPoint,_ b:CGPoint,_ c:NSColor,_ w:CGFloat=1) {let p=NSBezierPath();p.move(to:a);p.line(to:b);p.lineWidth=w;c.setStroke();p.stroke()}
func blend(_ a:CGPoint,_ b:CGPoint,_ t:Double)->CGPoint {
  let q=CGFloat(max(0,min(1,t)));let z=q*q*(3-2*q)
  return CGPoint(x:a.x+(b.x-a.x)*z,y:a.y+(b.y-a.y)*z)
}
func point(_ t:Double)->CGPoint {
    let keys:[(Double,CGPoint)] = [(0,CGPoint(x:175,y:214)),(0.22,CGPoint(x:175,y:214)),(0.95,CGPoint(x:335,y:285)),(1.75,CGPoint(x:615,y:282)),(2.4,CGPoint(x:698,y:173)),(3.15,CGPoint(x:698,y:173)),(3.95,CGPoint(x:380,y:95)),(4.5,CGPoint(x:198,y:244)),(14.15,CGPoint(x:198,y:244)),(14.8,CGPoint(x:440,y:285)),(15.45,CGPoint(x:680,y:205)),(16.3,CGPoint(x:520,y:130)),(17.8,CGPoint(x:520,y:130))]
    for i in 1..<keys.count where t <= keys[i].0 {
       return blend(keys[i-1].1,keys[i].1,(t-keys[i-1].0)/(keys[i].0-keys[i-1].0))
    }
    return keys.last!.1
}
func buttons(_ t:Double)->Int { if t>=2.72 && t<2.84 {return 1};if t>=4.88 && t<5.03 {return 2};if t>=16.4 && t<16.55 {return 1};return 0 }
func stage(_ t:Double)->(String,String,String) {
    if t<2.66 {return ("01","移动 · 蠕动","伸展 → 收尾 → 拱起 → 伸展，身体与位移同步")}
    if t<3.35 {return ("02","左键 · 小跳","点击即触发跳跃，不阻挡实际点击")}
    if t<4.8 {return ("03","转向 · 追逐","收拢身体时掉头，保持原版脸部细节")}
    if t<5.65 {return ("04","右键 · 招手","右键唤起招手动画")}
    if t<13.0 {return ("05","停留 · 等待","鼠标静止，满区休息、眨眼")}
    if t<14.15 {return ("06","闲置 · 缩起来","超过 8 秒，满区缩成一团")}
    if t<15.1 {return ("07","唤醒 · 继续追","鼠标再次移动，满区立刻醒来")}
    return ("08","可选 · 紫色光点","光点标记真实的点击中心")
}
func arrow(_ p:CGPoint) {
    // Representative normal arrow; hotspot is exactly p. No real system pointer moved.
    let v=NSBezierPath();v.move(to:p);v.line(to:plus(p,CGPoint(x:0,y:-19)))
    v.line(to:plus(p,CGPoint(x:5.5,y:-14)));v.line(to:plus(p,CGPoint(x:10,y:-23)))
    v.line(to:plus(p,CGPoint(x:14,y:-21)));v.line(to:plus(p,CGPoint(x:9.5,y:-12)))
    v.line(to:plus(p,CGPoint(x:18,y:-12)));v.close()
    color(0.13,0.15,0.20).setFill();v.fill();NSColor.white.setStroke();v.lineWidth=1.1;v.stroke()
}
let base=CGPoint(x:62,y:120),zoom:CGFloat=1.35
let screen=CGRect(x:0,y:0,width:856,height:340)
var follower=Follower()
var last=Tick(position:.zero,pose:.idle,speed:0,rippleAge:nil,resting:false)
for i in 0..<Int(duration*Double(fps)) {
   let t=Double(i)/Double(fps)
   let p=point(t),b=buttons(t)
   // Advance exact app implementation twice per output frame, just as at 60 Hz.
   let half=max(0,t-1/60.0)
   if i>0 { _=follower.tick(pointer:point(half),pressed:buttons(half),time:100+half,size:84,screens:[screen],reactions:true) }
   last=follower.tick(pointer:p,pressed:b,time:100+t,size:84,screens:[screen],reactions:true)
   fill(CGRect(x:0,y:0,width:width,height:height),color(0.94,0.94,0.97))
   label("MANQU  /  DESKTOP COMPANION",64,654,13,violet,.semibold)
   label("满区鼠标 1.1",61,590,48,ink,.heavy)
   label("真实 App 渲染逻辑 · 合成工作区",915,646,15,muted,.medium)
   rounded(CGRect(x:48,y:107,width:1184,height:467),22,color(0.992,0.991,1),color(0.87,0.86,0.92))
   // An isolated mock workspace for privacy; screen coords are only synthetic.
   fill(CGRect(x:63,y:539,width:1154,height:1),color(0.91,0.91,0.95))
   for (index,c) in [color(0.95,0.61,0.59),color(0.96,0.79,0.43),color(0.58,0.83,0.67)].enumerated() {
       c.setFill();NSBezierPath(ovalIn:CGRect(x:71+index*18,y:550,width:9,height:9)).fill()
   }
   label("满区 · 64 帧连续蠕动步态",130,546,12,muted,.medium)
   let mode=t>=15.1
   label(mode ? "紫色光点模式" : "系统指针模式",1080,546,12,violet,.semibold)
   // Fine dots provide obvious movement reference; no personal desktop shown.
   for x in stride(from:86.0,through:1193.0,by:34) {for y in stride(from:135.0,through:523.0,by:34) {
        color(0.83,0.83,0.91,0.40).setFill()
        NSBezierPath(ovalIn:CGRect(x:x,y:y,width:1.4,height:1.4)).fill()
   }}
   let realPoint=CGPoint(x:base.x+p.x*zoom,y:base.y+p.y*zoom)
   // Same app's actual PetView.draw. All artwork and poses from real atlas.
   petView.setTick(last)
   context.saveGState()
   context.translateBy(x:base.x+last.position.x*zoom-petView.bounds.midX*zoom,
                       y:base.y+last.position.y*zoom-petView.bounds.midY*zoom)
   context.scaleBy(x:zoom,y:zoom)
   petView.draw(petView.bounds)
   context.restoreGState()
   if mode || last.rippleAge != nil {
       marker.replacement=mode;marker.pulse=last.rippleAge
       context.saveGState();context.translateBy(x:realPoint.x-marker.bounds.midX*zoom,y:realPoint.y-marker.bounds.midY*zoom)
       context.scaleBy(x:zoom,y:zoom);marker.draw(marker.bounds);context.restoreGState()
   }
   if !mode {context.saveGState(); context.translateBy(x:realPoint.x,y:realPoint.y);context.scaleBy(x:1.25,y:1.25);arrow(.zero);context.restoreGState()}
   if last.pose.row>=11 {
       // The same rendered pose, enlarged (no alternate animation).
       rounded(CGRect(x:78,y:132,width:302,height:184),14,color(0.985,0.982,1,0.97),color(0.82,0.80,0.91))
       label("步态特写 · 同帧放大",93,292,13,violet,.semibold)
       let rect=CGRect(x:92,y:157,width:273,height:155)
       drawAtlas(renderAtlas,pose:last.pose,in:context,rect:rect)
       let k=(1-cos(2 * .pi * last.gaitPhase))/2
       let phase=last.gaitPhase<0.5 ? "收拢 · 拱起":"伸展 · 向前"
       label(phase,94,145,11,muted,.medium)
       rounded(CGRect(x:248,y:150,width:111,height:3),1.5,color(0.87,0.85,0.93))
       rounded(CGRect(x:248,y:150,width:111*CGFloat(k),height:3),1.5,violet)
   }
   let (num,head,desc)=stage(t)
   rounded(CGRect(x:63,y:51,width:42,height:36),9,violet)
   label(num,73,59,16,.white,.bold)
   label(head,121,56,23,ink,.semibold)
   label(desc,440,59,18,muted,.medium)
   // A subtle real-time idle counter, reassuring the real 8-second transition.
   if t>=5.65 && t<14.15 {
      let idle=max(0,t-4.99)
      label(String(format:"静置 %.1f s",idle),1090,60,14,violet,.semibold)
   }
   rounded(CGRect(x:64,y:35,width:1152,height:4),2,color(0.83,0.82,0.90))
   rounded(CGRect(x:64,y:35,width:1152*CGFloat(t/duration),height:4),2,violet)
   context.flush()
   FileHandle.standardOutput.write(Data(bytes:context.data!,count:width*height*4))
}
