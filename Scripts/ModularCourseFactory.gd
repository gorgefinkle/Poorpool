extends RefCounted
## R41S single source of truth for playable modular perimeter construction.
## All positions, connector ends, pocket mouths and floor cuts use centimetres.
const Kit = preload("res://Scripts/ModularBilliardsKit.gd")
const CORNER_LONG_CM := 18.104
const CORNER_END_CM := 16.258
const SIDE_LONG_CM := 24.0
const CONNECTOR_GUARD_OVERHANG_CM := 5.0
const SEAM_EPSILON_CM := 0.05
static func item(id:String, asset:String, x:float,y:float, yaw:float=0.0, length:float=0.0) -> Dictionary:
	var d:Dictionary={"id":id,"asset_id":asset,"x_cm":x,"y_cm":y,"z_cm":0.0,"yaw_deg":yaw}
	if length>0.0:d["size_cm"]={"length":length}
	return d

static func perimeter(length:float,width:float,prefix:String="perim_", exits:Dictionary={}) -> Array:
	var l:float=maxf(160.0,length)
	var w:float=maxf(90.0,width)
	var hx:=l*0.5
	var hy:=w*0.5
	# R42B: These are the actual end planes of the original sculpted R48
	# P01 / P02 meshes, NOT the R41S fictional 26cm shoulders.
	var half_run:float=hx-CORNER_LONG_CM-SIDE_LONG_CM
	var end_run:float=w-2.0*CORNER_END_CM
	var half_x_center:float=(hx-CORNER_LONG_CM+SIDE_LONG_CM)*0.5
	var pieces:Array=[]
	# True R48 pocket sockets: corner legs 18.104/16.258cm, side receiver 24cm each way.
	# Side pocket and four corner pocket receiver gaps are real missing rail geometry.
	pieces.append(item(prefix+"sw", "P01", -hx,-hy,0))
	pieces.append(item(prefix+"se", "P01", hx,-hy,90))
	pieces.append(item(prefix+"ne", "P01", hx,hy,180))
	pieces.append(item(prefix+"nw", "P01", -hx,hy,270))
	pieces.append(item(prefix+"south_pocket","P02",0,-hy,180))
	pieces.append(item(prefix+"north_pocket","P02",0,hy,0))
	pieces.append(item(prefix+"south_w", "S01", -half_x_center,-hy,180,half_run))
	pieces.append(item(prefix+"south_e", "S01", half_x_center,-hy,180,half_run))
	pieces.append(item(prefix+"north_w", "S01", -half_x_center,hy,0,half_run))
	pieces.append(item(prefix+"north_e", "S01", half_x_center,hy,0,half_run))
	for side in ["west","east"]:
		var xpos:float=-hx if side=="west" else hx
		var facing:float=90.0 if side=="west" else 270.0
		var opening:Dictionary=exits.get(side,{})
		if opening.is_empty():
			pieces.append(item(prefix+side,"S01",xpos,0,facing,end_run))
		else:
			var gap:float=float(opening.get("width_cm",0.0))
			var remainder:float=(end_run-gap)*0.5
			if remainder < Kit.MIN_WALL_LENGTH_CM:
				# Validation rejects an impossible opening rather than secretly
				# replacing physical railing with an invisible blocker.
				pieces.append(item(prefix+side,"S01",xpos,0,facing,end_run))
			else:
				for suffix in ["a","b"]:
					var direction:float=-1.0 if suffix=="a" else 1.0
					var cy:float=direction*(gap+remainder)*0.5
					pieces.append(item(prefix+side+"_"+suffix,"S01",xpos,cy,facing,remainder))
	return pieces

static func new_modular_hole(index:int,length:float,width:float,variant:int=0) -> Dictionary:
	var prefix: String = "perim_"
	var field:=item("floor", "F01",0,0)
	field["size_cm"]={"length":length,"width":width}
	field["perimeter_managed"]=true
	var parts:Array=[field]
	parts.append_array(perimeter(length,width,prefix))
	var targets:= ["north_pocket","se","nw","south_pocket","ne","sw"]
	var target:String=targets[index%targets.size()]
	var qx:float= -length*0.27 + float(index%3)*length*0.045
	var qy:float= -width*0.22 + float((index/3)%3)*width*0.07
	var sx:float= length*0.01 + float(index%4)*length*0.035
	var sy:float= width*0.02 + float(index%3)*width*0.04
	var par:int=3
	# Each hole has a distinct physical configuration, not just different ball positions.
	# Rail dividers are actual bumper/wood/graphite geometry with real colliders.
	if variant>=1:
		var obstacle:=item("bank_a", "S01",length*(0.14 if index%2==0 else -0.16), width*(0.21 if index%2==0 else -0.18),25.0 if index%2==0 else -35.0, 32.0+float(index%4)*7.0)
		parts.append(obstacle)
		par=4
	if variant>=2:
		var obstacle_b:=item("bank_b", "S01",length*0.16, -width*0.22,-22.0+float(index%3)*16.0,27.0+float(index%3)*8.0)
		parts.append(obstacle_b)
		par=4
	if variant>=3:
		var corner:=item("bend_feature", "iC01" if index%2==0 else "oC01", length*0.09,width*0.11,90.0*float(index%4))
		parts.append(corner)
		par=5
	if variant>=4:
		var cup:=item("inside_corner_goal", "iP01",length*0.24,width*0.25,180.0)
		parts.append(cup)
		target="inside_corner_goal"
		par=5
	return {"format":"PoolBoyLevel/R50","name":"%02d — %s" % [index+1,["Opening Break","North Rail","Corner Run","Crossbank","Side Pocket","Return Bank","Long Angle","Rail Split","Cross Cut","Double Cushion","Offset Rails","Tight Turn","Nested Corner","Bank Gallery","Split Approach","Inner Receiver","Final Approach","The Championship"][index]], "pieces":parts,"links":[],"start":{"x_cm":qx,"y_cm":qy,"z_cm":0}, "score_start":{"x_cm":sx,"y_cm":sy,"z_cm":0},"goal_piece_id":prefix+target if target!="inside_corner_goal" else target,"par":par,"perimeter_managed":true,"kit_version":"R41S", "level_number":index+1}

static func validate_perimeter(pieces:Array) -> Array[String]:
	var errors:Array[String]=[]
	var by_id:Dictionary={}
	for part in pieces:
		by_id[str(part.get("id",""))]=part
	for floor_rec in pieces:
		if str(floor_rec.get("asset_id",""))!="F01":continue
		if not bool(floor_rec.get("perimeter_managed",str(floor_rec.get("id",""))=="floor")):continue
		var fid:String=str(floor_rec.get("id",""))
		var prefix:String="perim_" if fid=="floor" else "floorrail_"+fid+"_"
		var dim:Dictionary=floor_rec.get("size_cm",{})
		var length:float=float(dim.get("length",Kit.R48_REFERENCE_LENGTH_CM))
		var width:float=float(dim.get("width",Kit.R48_REFERENCE_WIDTH_CM))
		if length<160.0 or width<90.0:
			errors.append(fid+": managed F01 requires >=160 by 90 cm")
			continue
		var exits:Dictionary=floor_rec.get("edge_exits",{})
		for side in exits.keys():
			if side not in ["west","east"]:
				errors.append(fid+": unsupported exit side "+str(side))
				continue
			if float(exits[side].get("width_cm",0)) > width-2.0*CORNER_END_CM-2.0*Kit.MIN_WALL_LENGTH_CM:
				errors.append(fid+": exit overlaps pocket arms or leaves too-short railing")
		var expected:Array=perimeter(length,width,prefix,exits)
		var center:=Vector2(float(floor_rec.get("x_cm",0)),float(floor_rec.get("y_cm",0)))
		var rotation:float=float(floor_rec.get("yaw_deg",0))
		for part in expected:
			var id:String=str(part["id"])
			if not by_id.has(id):
				errors.append("Missing physical perimeter: "+id)
				continue
			var found:Dictionary=by_id[id]
			if str(found.get("asset_id",""))!=str(part["asset_id"]):
				errors.append("Wrong perimeter section: "+id)
				continue
			var offset:Vector2=Vector2(float(part["x_cm"]),float(part["y_cm"])).rotated(deg_to_rad(rotation))+center
			if offset.distance_to(Vector2(float(found.get("x_cm",0)),float(found.get("y_cm",0))))>SEAM_EPSILON_CM:
				errors.append("Perimeter section displaced: "+id)
			if absf(wrapf(float(found.get("yaw_deg",0))-float(part["yaw_deg"])-rotation,-180.0,180.0))>0.1:
				errors.append("Perimeter section rotated: "+id)
			if absf(float(found.get("z_cm",0))-float(floor_rec.get("z_cm",0)))>SEAM_EPSILON_CM:
				errors.append("Perimeter height mismatch: "+id)
			if str(part["asset_id"])=="S01" and absf(float(found.get("size_cm",{}).get("length",0))-float(part["size_cm"]["length"]))>SEAM_EPSILON_CM:
				errors.append("Perimeter segment length mismatch: "+id)
		var wanted:Dictionary={}
		for part in expected:wanted[str(part["id"])]=true
		for part in pieces:
			var id:String=str(part.get("id",""))
			if id.begins_with(prefix) and not wanted.has(id):
				errors.append("Unexpected overlapping perimeter section: "+id)
	return errors

# Managed F01 playing surfaces and the source-backed S01 wall cross-sections
# must never overlap at equal height. Touching end planes are valid joints.
static func _rect_axes(rec:Dictionary) -> Array[Vector2]:
	var theta:float=deg_to_rad(float(rec.get("yaw_deg",0.0)))
	return [Vector2.RIGHT.rotated(theta),Vector2.DOWN.rotated(theta)]

static func _same_level_rectangles_overlap(a:Dictionary,b:Dictionary) -> bool:
	if absf(float(a.get("z_cm",0))-float(b.get("z_cm",0)))>0.05:return false
	var axes_a:Array[Vector2]=_rect_axes(a)
	var axes_b:Array[Vector2]=_rect_axes(b)
	var aa:Dictionary=a.get("size_cm",{})
	var bb:Dictionary=b.get("size_cm",{})
	var ha:=Vector2(float(aa.get("length",Kit.R48_REFERENCE_LENGTH_CM))*0.5,float(aa.get("width",Kit.R48_REFERENCE_WIDTH_CM))*0.5)
	var hb:=Vector2(float(bb.get("length",Kit.R48_REFERENCE_LENGTH_CM))*0.5,float(bb.get("width",Kit.R48_REFERENCE_WIDTH_CM))*0.5)
	var delta:=Vector2(float(b.get("x_cm",0))-float(a.get("x_cm",0)),float(b.get("y_cm",0))-float(a.get("y_cm",0)))
	for n in [axes_a[0],axes_a[1],axes_b[0],axes_b[1]]:
		var range_a:float=ha.x*absf(n.dot(axes_a[0]))+ha.y*absf(n.dot(axes_a[1]))
		var range_b:float=hb.x*absf(n.dot(axes_b[0]))+hb.y*absf(n.dot(axes_b[1]))
		if range_a+range_b-absf(n.dot(delta))<=SEAM_EPSILON_CM:return false
	return true

static func validate_overlaps(pieces:Array) -> Array[String]:
	var faults:Array[String]=[]
	for i in range(pieces.size()):
		var a:Dictionary=pieces[i]
		var ida:String=str(a.get("asset_id",""))
		if ida not in ["F01","S01"]:continue
		for j in range(i+1,pieces.size()):
			var b:Dictionary=pieces[j]
			if str(b.get("asset_id",""))!=ida:continue
			if ida=="F01":
				if _same_level_rectangles_overlap(a,b):
					faults.append("Overlapping same-height playing areas: %s and %s" % [a.get("id",""),b.get("id","")])
				continue
			if absf(float(a.get("z_cm",0))-float(b.get("z_cm",0)))>SEAM_EPSILON_CM:continue
			var axes_a:Array[Vector2]=_rect_axes(a)
			var axes_b:Array[Vector2]=_rect_axes(b)
			if absf(axes_a[0].cross(axes_b[0]))>0.0005:continue
			var ac:=Vector2(float(a.get("x_cm",0)),float(a.get("y_cm",0)))
			var bc:=Vector2(float(b.get("x_cm",0)),float(b.get("y_cm",0)))
			var delta:Vector2=bc-ac
			if absf(delta.cross(axes_a[0]))>SEAM_EPSILON_CM:continue
			var x_delta:float=absf(delta.dot(axes_a[0]))
			var length_a:float=float(a.get("size_cm",{}).get("length",100))
			var length_b:float=float(b.get("size_cm",{}).get("length",100))
			if (length_a+length_b)*0.5-x_delta>SEAM_EPSILON_CM:
				faults.append("Overlapping source-wall segments: %s and %s" % [a.get("id",""),b.get("id","")])
	return faults

static func validate_deck_joint(deck:Dictionary,src:Dictionary,dst:Dictionary) -> Array[String]:
	var faults:Array[String]=[]
	var dock_width:float=float(deck.get("size_cm",{}).get("width",65))
	var length:float=float(deck.get("size_cm",{}).get("length",140))
	var source_yaw:float=float(src.get("yaw_deg",0))
	var target_yaw:float=float(dst.get("yaw_deg",0))
	if absf(wrapf(source_yaw-target_yaw,-180.0,180.0))>0.01:
		faults.append("Platform joint floor headings differ")
	var dir:Vector2=(Vector2(float(dst.get("x_cm",0)),float(dst.get("y_cm",0)))-Vector2(float(src.get("x_cm",0)),float(src.get("y_cm",0)))).rotated(-deg_to_rad(source_yaw))
	if absf(dir.y)>SEAM_EPSILON_CM:
		faults.append("Platform joint floors are laterally misaligned")
	var sign_x:float=1.0 if dir.x>=0.0 else -1.0
	var side_a:String="east" if sign_x>0 else "west"
	var side_b:String="west" if sign_x>0 else "east"
	if str(deck.get("exit_from",""))!=side_a or str(deck.get("exit_to",""))!=side_b:
		faults.append("Platform joint connector points into incorrect walls")
	var expected_gap:float=absf(dir.x)-(float(src.get("size_cm",{}).get("length",Kit.R48_REFERENCE_LENGTH_CM))+float(dst.get("size_cm",{}).get("length",Kit.R48_REFERENCE_LENGTH_CM)))*0.5
	if absf(length-expected_gap)>SEAM_EPSILON_CM:
		faults.append("Platform joint play areas overlap or have a lengthwise gap")
	var midpoint:Vector2=(Vector2(float(src.get("x_cm",0)),float(src.get("y_cm",0)))+Vector2(float(dst.get("x_cm",0)),float(dst.get("y_cm",0))))*0.5
	if midpoint.distance_to(Vector2(float(deck.get("x_cm",0)),float(deck.get("y_cm",0))))>SEAM_EPSILON_CM:
		faults.append("Platform joint deck is not centered between felt edges")
	if absf(float(deck.get("z_cm",0))-float(src.get("z_cm",0)))>SEAM_EPSILON_CM:
		faults.append("Platform joint near felt is above/below source table")
	var rise:float=float(dst.get("z_cm",0))-float(src.get("z_cm",0))
	if str(deck.get("asset_id",""))=="R01" and absf(float(deck.get("rise_cm",0))-rise)>SEAM_EPSILON_CM:
		faults.append("Platform joint far felt height differs from ramp end")
	if str(deck.get("asset_id",""))=="B01" and absf(rise)>SEAM_EPSILON_CM:
		faults.append("Level bridge cannot join different felt heights")
	var heading:float=wrapf(source_yaw+(180.0 if sign_x<0 else 0.0),-180.0,180.0)
	if absf(wrapf(float(deck.get("yaw_deg",0))-heading,-180.0,180.0))>0.01:
		faults.append("Platform joint ramp/bridge faces the wrong way")
	# Source end guards terminate EXACTLY at the outermost edge of the
	# ramp's visible, collidable wood. A wider cut leaves an invisible hazard.
	var required_opening:float=dock_width+CONNECTOR_GUARD_OVERHANG_CM*2.0
	for floor_rec in [src,dst]:
		var side:String=side_a if floor_rec==src else side_b
		var exits:Dictionary=floor_rec.get("edge_exits",{})
		if not exits.has(side):
			faults.append("Platform joint missing real guard-rail opening on "+str(floor_rec.get("id","")))
		elif absf(float(exits[side].get("width_cm",0))-required_opening)>SEAM_EPSILON_CM:
			faults.append("Guard end does not butt against deck sidewall on "+str(floor_rec.get("id","")))
	return faults
