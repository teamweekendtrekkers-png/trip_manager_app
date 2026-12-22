const homeRows = <String,String>{
 'stories':'Story highlights','trust':'Travel with us','trips':'Upcoming departures',
 'two':'2 Days / 1 Night','three':'3 Days / 2 Nights','long':'Long weekend trips',
 'categories':'Explore by experience','special':'Special departures',
 'videos':'Traveller films','batches':'Departure calendar','reviews':'Google reviews',
 'steps':'How it works','why':'Why travel with us','contact':'Plan your weekend',
};

Map<String,dynamic> explorerDefaults() => {
 'order':homeRows.keys.toList(),'hidden':<String>[], 'featured':<String>[],
 'titles': <String,dynamic>{for(final key in homeRows.keys) key:''},
 'start':'','end':'','accent':'#087F73','motion':true,'quickLinks':true,
 'bannerSeconds':3,'compact':true,
};

void validateDesigner(Map data){
 if(!const ['classic','explorer'].contains(data['homeLayout']??'classic')){
  throw const FormatException('Choose Classic or Explorer.');
 }
 final x=data['explorer'];
 if(x==null)return;
 for(final key in ['order','hidden','featured']){
  final list=x[key];
  if(list is! List || list.toSet().length!=list.length ||
    list.any((v)=>v is! String || (key!='featured' && !homeRows.containsKey(v))) ||
    key=='order' && list.length!=homeRows.length){
   throw const FormatException('Check homepage sections and selected trips.');
  }
 }
 if(!RegExp(r'^#[a-fA-F0-9]{6}$').hasMatch('${x['accent']}') ||
   x['bannerSeconds'] is! int || x['bannerSeconds']<2 || x['bannerSeconds']>15 ||
   ['motion','compact','quickLinks'].any((k)=>x[k] is! bool) ||
   (x['titles'] as Map).values.any((v)=>v is! String||v.length>60)){
  throw const FormatException('Check the Explorer appearance settings.');
 }
 for(final k in ['start','end']){
  final v=x[k];
  if(v is! String || v!='' && DateTime.tryParse(v)?.toIso8601String().split('T').first!=v){
   throw const FormatException('Choose a valid promotion date.');
  }
 }
 if(x['end']!='' && (x['start'] as String).compareTo(x['end'])>0){
  throw const FormatException('Promotion must end on or after the start date.');
 }
}
