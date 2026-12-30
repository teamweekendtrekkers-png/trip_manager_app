import 'dart:io';
import 'package:excel/excel.dart' show Excel, TextCellValue;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/pickup_service.dart';

const starterPoints = [
  'I understand the activities and risks described in the itinerary.',
  'I have considered my fitness for the planned activities.',
  'I will look after my personal belongings.',
  'Weather, road conditions or safety concerns may change the itinerary.',
  'I will follow the captain’s safety instructions.',
  'I have read the cancellation and refund policy.',
  'I understand the Organizer’s role as described in the trip details.',
];

String _phone(String value) => value.replaceAll(RegExp('[^0-9]'), '')
    .replaceFirst(RegExp(r'^(91|0)(?=[0-9]{10}$)'), '');

typedef Entry = Map<String,dynamic>;
List<Entry> matchReceipts(List<Entry> parties, List<Entry> receipts, int version) {
  String key(String name,String phone) => _phone(phone)+'/'+name.trim().toLowerCase().replaceAll(RegExp(r'\s+'),' ');
  final unmatched = {for(final r in receipts.where((r)=>r['version']==version)) key(r['name'],r['phone']):r};
  final rows=<Entry>[];
  for(final party in parties){
    final names=[party['lead_name'],...?party['passenger_names'] as List?];
    for(int i=0;i<party['party_size'];i++){
      final name=i<names.length ? names[i]?.toString()??'' : '';
      final phone=party['phone']?.toString()??'';
      final receipt=unmatched.remove(key(name,phone));
      rows.add({'name':name.isEmpty?'Traveller '+(i+1).toString():name,'phone':phone,
        'status':receipt==null?'Pending':'Acknowledged',...?receipt});
    }
  }
  for(final r in unmatched.values){rows.add({...r,'status':'Unmatched'});}
  for(final r in receipts.where((r)=>r['version']!=version)){rows.add({...r,'status':'Earlier version'});}
  return rows;
}

class Acknowledgements extends StatefulWidget {
  final PickupService api;
  final PickupDeparture trip;
  const Acknowledgements(this.api,this.trip,{super.key});
  @override
  State<Acknowledgements> createState()=>_AcknowledgementsState();
}

class _AcknowledgementsState extends State<Acknowledgements>{
  final editor=TextEditingController();
  bool busy=false,enabled=false,dirty=false,active=false;
  int version=0;
  String? error;
  List<Entry> options=[],rows=[];
  String get slug=>widget.trip.slug;
  String get link=>'https://www.teamweekendtrekkers.com/pickup/acknowledge.html?trip='+Uri.encodeQueryComponent(slug);
  List<String> get points=>editor.text.split('\n').map((s)=>s.trim()).where((s)=>s.isNotEmpty).toList();
  @override
  void initState(){super.initState();run(load);}
  @override
  void dispose(){editor.dispose();super.dispose();}
  void notify(String message){
    if(mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(message)));
  }
  Future<void> run(Future<void> Function() task) async {
    if(busy)return;
    setState((){busy=true;error=null;});
    try{await task();}catch(e){
      error=e is StateError?e.message:'Could not complete this action. Please retry.';
    }finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> load() async {
    final all=await widget.api.termsOptions();
    final current=all.firstWhere((r)=>r['slug']==slug);
    final parties=await widget.api.checkIns(slug);
    final records=await widget.api.receipts(slug);
    if(!mounted)return;
    options=all;
    version=current['ack_version'];
    enabled=current['ack_enabled'];
    active=enabled && current['open']==true;
    editor.text=(current['ack_points'] as List).join('\n');
    rows=matchReceipts(parties,records,version);
    dirty=false;
  }
  Future<void> save() async {
    if((enabled && points.isEmpty)||points.length>30||points.any((p)=>p.length>600)){
      throw StateError('Use 1–30 points of up to 600 characters each when enabled.');
    }
    await widget.api.saveTerms(slug,enabled,points);
    await load();
    notify('Acknowledgement settings saved');
  }
  Future<void> message([Entry? pending]) async {
    var number=pending==null?'':_phone(pending['phone']);
    if(number.length==10)number='91'+number;
    final body=(pending==null?'Please read and acknowledge the trip guidelines':'Reminder to acknowledge the trip guidelines')+
      ' for '+widget.trip.title+' ('+widget.trip.date+'). Each traveller should respond separately using the booking phone number.\n'+link;
    if(!await launchUrl(Uri.https('wa.me','/'+number,{'text':body}),mode:LaunchMode.externalApplication)){
      throw StateError('Could not open WhatsApp. Copy the link instead.');
    }
  }
  Future<void> export() async {
    final book=Excel.createExcel();
    final sheet=book[book.getDefaultSheet()!];
    void add(List<String> values)=>sheet.appendRow(values.map((s)=>TextCellValue(s)).toList());
    add(['Trip','Date','Name','Booking phone','Status','Version','Accepted at','Receipt','Accepted points']);
    for(final r in rows){
      add([widget.trip.title,widget.trip.date,r['name'],r['phone'],r['status'],
        (r['version']??version).toString(),r['accepted_at']??'',r['id']??'',(r['points'] as List?)?.join('\n')??'']);
    }
    final dir=Platform.isWindows?await getDownloadsDirectory():await getTemporaryDirectory();
    if(dir==null)throw StateError('Downloads unavailable');
    final file=File(dir.path+'/acknowledgements-'+slug+'-'+DateTime.now().millisecondsSinceEpoch.toString()+'.xlsx');
    await file.writeAsBytes(book.encode()!);
    if(Platform.isWindows){notify('Saved in Downloads');}else{await Share.shareXFiles([XFile(file.path)]);}
  }
  @override
  Widget build(BuildContext context){
    final ready=active&&!dirty&&!busy;
    final done=rows.where((r)=>r['status']=='Acknowledged').length;
    final pending=rows.where((r)=>r['status']=='Pending').length;
    return Scaffold(appBar:AppBar(title:const Text('Acknowledgements'),actions:[
      IconButton(onPressed:busy||dirty?null:()=>run(load),icon:const Icon(Icons.refresh),tooltip:'Refresh'),
    ]),body:Center(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:760),child:ListView(padding:const EdgeInsets.all(16),children:[
      Text(widget.trip.title,style:Theme.of(context).textTheme.titleLarge),
      Text(widget.trip.date),
      if(busy)const LinearProgressIndicator(),
      if(error!=null)Text(error!,style:TextStyle(color:Theme.of(context).colorScheme.error)),
      if(version>0)...[
        SwitchListTile(contentPadding:EdgeInsets.zero,title:const Text('Enable separate acknowledgement link'),
          subtitle:Text(active?'Live · version '+version.toString():'Link inactive until saved, enabled and departure open'),
          value:enabled,onChanged:busy?null:(v)=>setState((){enabled=v;dirty=true;})),
        Wrap(spacing:8,children:[
          PopupMenuButton<List<String>>(enabled:!busy,onSelected:(p)=>setState((){editor.text=p.join('\n');dirty=true;}),
            itemBuilder:(_)=>[
              const PopupMenuItem(value:starterPoints,child:Text('Starter points')),
              for(final o in options)if(o['slug']!=slug&&(o['ack_points'] as List).isNotEmpty)
                PopupMenuItem(value:List<String>.from(o['ack_points']),child:Text(o['departure_date']+' · '+o['title'])),
            ],child:const Padding(padding:EdgeInsets.all(12),child:Text('Reuse points ▾'))),
          TextButton(onPressed:points.isEmpty?null:()=>showDialog<void>(context:context,builder:(ctx)=>AlertDialog(
            title:Text(widget.trip.title),content:SingleChildScrollView(child:Text(points.map((p)=>'☐  '+p).join('\n\n'))),
            actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Close'))])),child:const Text('Preview')),
        ]),
        TextField(controller:editor,enabled:!busy,minLines:4,maxLines:12,onChanged:(_)=>setState(()=>dirty=true),
          decoration:const InputDecoration(labelText:'Disclaimer points',hintText:'One point per line',border:OutlineInputBorder())),
        const Text('One point per line. Editing saved wording creates a new version. Travellers must acknowledge it again. Earlier responses are kept.'),
        FilledButton(onPressed:busy||!dirty?null:()=>run(save),child:const Text('Save settings')),
        Wrap(spacing:8,children:[
          OutlinedButton(onPressed:ready?()=>run(()async{await Clipboard.setData(ClipboardData(text:link));notify('Link copied');}):null,child:const Text('Copy acknowledgement link')),
          OutlinedButton(onPressed:ready?()=>run(()=>message()):null,child:const Text('WhatsApp')),
          TextButton(onPressed:ready?()=>launchUrl(Uri.parse(link)):null,child:const Text('Open form')),
        ]),
        const Divider(height:32),
        Text('Checked in: '+(done+pending).toString()+' · Acknowledged: '+done.toString()+' · Pending: '+pending.toString()),
        const Text('Matched by traveller name and booking phone. Early or unmatched responses appear separately.'),
        OutlinedButton(onPressed:busy||rows.isEmpty?null:()=>run(export),child:const Text('Download Excel')),
        for(final r in rows)ListTile(contentPadding:EdgeInsets.zero,title:Text(r['name']+' · '+r['status']),
          subtitle:Text([r['phone'],if(r['accepted_at']!=null)r['accepted_at']].join(' · ')),
          trailing:ready&&r['status']=='Pending'?TextButton(onPressed:()=>run(()=>message(r)),child:const Text('Remind')):null,
          onTap:r['points']==null?null:()=>showDialog<void>(context:context,builder:(ctx)=>AlertDialog(
            title:Text('Version '+r['version'].toString()),content:SingleChildScrollView(child:Text((r['points'] as List).join('\n\n'))),
            actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Close'))]))),
      ]
    ]))));
  }
}
