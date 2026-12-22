import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/home_designer.dart';

class HomeDesigner extends StatelessWidget {
 const HomeDesigner({super.key, required this.data,required this.trips,required this.update});
 final Map<String,dynamic> data;
 final List<Map<String,dynamic>> trips;
 final ValueChanged<Map<String,dynamic>> update;
 @override
 Widget build(BuildContext context){
  final x=jsonDecode(jsonEncode(data['explorer']??explorerDefaults())) as Map<String,dynamic>;
  final order=x['order'] as List, hidden=x['hidden'] as List, picks=x['featured'] as List;
  final layout=data['homeLayout']??'classic';
  void save()=>update({'homeLayout':layout,'explorer':x});
  void move(int i,int n){order.insert(n,order.removeAt(i));save();}
  return Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(
   crossAxisAlignment:CrossAxisAlignment.stretch, children:[
   Text('Homepage designer',style:Theme.of(context).textTheme.titleLarge),
   const Text('Classic keeps the current homepage. Explorer adds a photo banner and collections. Individual trip layouts stay unchanged.'),
   Wrap(spacing:8,children:[for(final name in ['classic','explorer'])
    ChoiceChip(label:Text(name=='classic'?'Classic':'Explorer'),selected:layout==name,
     onSelected:(_)=>update({'homeLayout':name,'explorer':x}))]),
   OutlinedButton.icon(icon:const Icon(Icons.open_in_new),label:Text('Preview $layout in browser'),
    onPressed:()async{
     final uri=Uri.https('www.teamweekendtrekkers.com','/',{'homePreview':'$layout'}).replace(fragment:base64Url.encode(utf8.encode(jsonEncode(x))));
     if(!await launchUrl(uri,mode:LaunchMode.externalApplication)&&context.mounted){
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Could not open preview.')));
     }
    }),
   const Text('Preview uses published trips and images with your layout settings. Review and publish to change the homepage.'),
   ExpansionTile(title:const Text('Banner and cards'), children:[
    for(final e in {'quickLinks':'Quick filters','motion':'Banner rotation and transitions','compact':'Compact trip cards'}.entries)
     SwitchListTile(title:Text(e.value),value:x[e.key] as bool,onChanged:(v){x[e.key]=v;save();}),
    Text("Banner interval · ${x['bannerSeconds']} seconds"),
    Slider(min:2,max:15,divisions:13,value:(x['bannerSeconds'] as int).toDouble(),onChanged:(v){x['bannerSeconds']=v.round();save();}),
    Wrap(spacing:6,children:[for(final e in {'#087F73':'Teal','#163F35':'Forest','#994316':'Sunset','#26577C':'Ocean'}.entries)
     ChoiceChip(avatar:CircleAvatar(backgroundColor:Color(int.parse('FF'+e.key.substring(1),radix:16))),label:Text(e.value),selected:x['accent']==e.key,onSelected:(_){x['accent']=e.key;save();})]),
    const Text('Edit hero photos in Hero. The banner rotates through available featured covers. Manage the main trip carousel in Trip order.'),
   ]),
   ExpansionTile(title:const Text('Special departures and banner photos'),children:[
    const Text('Choose trips in display order. Leave dates blank for an ongoing promotion. Dates use India time.'),
    for(final k in ['start','end'])ListTile(title:Text(k=='start'?'Show from':'Show through'),
     subtitle:Text(x[k]==''?'Any date':x[k] as String),
     trailing:IconButton(icon:const Icon(Icons.clear),onPressed:(){x[k]='';save();}),
     onTap:()async{
      final day=await showDatePicker(context:context,initialDate:DateTime.tryParse(x[k] as String)??DateTime.now(),firstDate:DateTime(2020),lastDate:DateTime(2100));
      if(day!=null&&context.mounted){x[k]=day.toIso8601String().split('T').first;save();}
     }),
    for(final t in trips)if(t['id'] is String)
     CheckboxListTile(title:Text("${t['title']??t['id']}"),value:picks.contains(t['id']),onChanged:(v){
      if(v==true){picks.add(t['id']);}else{picks.remove(t['id']);}save();
     }),
   ]),
   ExpansionTile(title:const Text('Sections and visibility'),subtitle:const Text('Drag to reorder. Empty collections stay hidden.'),
    children:[ReorderableListView.builder(shrinkWrap:true,physics:const NeverScrollableScrollPhysics(),buildDefaultDragHandles:false,
     itemCount:order.length,onReorder:(i,n)=>move(i,n>i?n-1:n),
     itemBuilder:(context,i){
      final k=order[i] as String;
      return ListTile(key:ValueKey(k),contentPadding:EdgeInsets.zero,
       leading:ReorderableDragStartListener(index:i,child:const Icon(Icons.drag_handle)),
       title:Text(x['titles'][k]==''?homeRows[k]!:x['titles'][k] as String),
       onTap:['stories','trust','contact'].contains(k)?null:()async{
        var value=x['titles'][k] as String;
        final result=await showDialog<String>(context:context,builder:(ctx)=>AlertDialog(title:Text(homeRows[k]!),
         content:TextFormField(initialValue:value,maxLength:60,decoration:const InputDecoration(hintText:'Blank uses original heading'),onChanged:(v)=>value=v),
         actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(ctx,value.trim()),child:const Text('Apply'))]));
        if(result!=null&&context.mounted){x['titles'][k]=result;save();}
       },
       trailing:Switch(value:!hidden.contains(k),onChanged:(v){if(v){hidden.remove(k);}else{hidden.add(k);}save();}));
     })]),
  ])));
 }
}
