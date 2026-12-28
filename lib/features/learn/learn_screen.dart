import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../auth/auth_screen.dart';

class LearnScreen extends StatefulWidget {
  const LearnScreen({super.key});
  @override
  State<LearnScreen> createState() => _LearnScreenState();
}

class _LearnScreenState extends State<LearnScreen> {
  final db = Supabase.instance.client;
  late Future<List<Map<String, dynamic>>> roomsFuture;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    roomsFuture = loadRooms();
  }

  Future<List<Map<String, dynamic>>> loadRooms() async {
    final user = db.auth.currentUser;
    if (user == null) return [];
    final raw = await db.from('classrooms')
      .select('id,name,description,join_code,created_at')
      .order('created_at', ascending: false);
    final rooms = List<Map<String, dynamic>>.from(raw);
    if (rooms.isEmpty) return rooms;
    final ids = rooms.map((r) => r['id'] as String).toList();
    final likes = await db.from('classroom_likes')
      .select('classroom_id,user_id').inFilter('classroom_id', ids);
    final comments = await db.from('classroom_comments')
      .select('classroom_id').inFilter('classroom_id', ids);
    final counts = <String,int>{}, replies = <String,int>{};
    final mine = <String>{};
    for (final x in likes) {
      final id = x['classroom_id'] as String;
      counts[id] = (counts[id] ?? 0) + 1;
      if (x['user_id'] == user.id) mine.add(id);
    }
    for (final x in comments) {
      final id = x['classroom_id'] as String;
      replies[id] = (replies[id] ?? 0) + 1;
    }
    for (final r in rooms) {
      final id = r['id'] as String;
      r['like_count'] = counts[id] ?? 0;
      r['comment_count'] = replies[id] ?? 0;
      r['liked'] = mine.contains(id);
    }
    return rooms;
  }

  void reload() {
    if (mounted) setState(() => roomsFuture = loadRooms());
  }

  void toast(String s) {
    if (mounted) ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(s)));
  }

  Future<bool> requireUser() async {
    if (db.auth.currentUser != null) return true;
    await showModalBottomSheet<void>(context: context, useSafeArea: true,
      isScrollControlled: true, showDragHandle: true,
      builder: (_) => const AuthScreen());
    return db.auth.currentUser != null;
  }

  Future<void> createRoom() async {
    if (!await requireUser() || !mounted) return;
    final name = TextEditingController(), desc = TextEditingController();
    final ok = await showDialog<bool>(context: context, builder: (ctx) =>
      AlertDialog(title: const Text('Create a classroom'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: name, maxLength: 100,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Classroom name')),
          TextField(controller: desc, maxLines: 3, maxLength: 300,
            decoration: const InputDecoration(labelText: 'What will you learn?')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Create')),
        ]));
    if (ok != true || name.text.trim().length < 2) {
      name.dispose(); desc.dispose(); return;
    }
    setState(() => busy = true);
    try {
      await db.from('classrooms').insert({
        'owner_id': db.auth.currentUser!.id,
        'name': name.text.trim(), 'description': desc.text.trim()});
      reload(); toast('Classroom created. You are the teacher.');
    } on PostgrestException catch (e) { toast(e.message); }
    catch (_) { toast('Could not create the classroom. Try again.'); }
    finally {
      name.dispose(); desc.dispose();
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> joinRoom() async {
    if (!await requireUser() || !mounted) return;
    final code = TextEditingController();
    final ok = await showDialog<bool>(context: context, builder: (ctx) =>
      AlertDialog(title: const Text('Join a classroom'),
        content: TextField(controller: code,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(labelText: 'Invitation code')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Join')),
        ]));
    if (ok != true || code.text.trim().isEmpty) { code.dispose(); return; }
    setState(() => busy = true);
    try {
      await db.rpc('join_classroom_with_code',
        params: {'p_join_code': code.text.trim()});
      reload(); toast('You joined the classroom.');
    } on PostgrestException catch (e) { toast(e.message); }
    catch (_) { toast('Could not join. Check the code and try again.'); }
    finally {
      code.dispose();
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> toggleLike(Map<String,dynamic> room) async {
    if (!await requireUser() || !mounted) return;
    final id = room['id'] as String, was = room['liked'] == true;
    setState(() {
      room['liked'] = !was;
      room['like_count'] = (room['like_count'] as int) + (was ? -1 : 1);
    });
    try {
      if (was) {
        await db.from('classroom_likes').delete()
          .eq('classroom_id', id).eq('user_id', db.auth.currentUser!.id);
      } else {
        await db.from('classroom_likes').insert({
          'classroom_id': id, 'user_id': db.auth.currentUser!.id});
      }
    } catch (_) { toast('Could not save your like.'); reload(); }
  }

  Future<void> showComments(Map<String,dynamic> room) async {
    if (!await requireUser() || !mounted) return;
    await showModalBottomSheet<void>(context: context, useSafeArea: true,
      isScrollControlled: true, showDragHandle: true,
      builder: (_) => _Comments(db: db, roomId: room['id'] as String,
        roomName: room['name'] as String, changed: reload));
  }

  Future<void> shareRoom(Map<String,dynamic> room) async {
    final name = room['name'] as String? ?? 'VYRA classroom';
    final code = room['join_code'] as String? ?? '';
    final desc = room['description'] as String? ?? '';
    final message = 'Join my "' + name + '" classroom on VYRA!\n\n' +
      'Invitation code: ' + code + '\n\n' +
      (desc.trim().isEmpty ? '' : desc.trim() + '\n\n') +
      'Open VYRA and choose Learn → Join with code.';
    try { await Share.share(message, subject: 'Join ' + name + ' on VYRA'); }
    catch (_) { toast('Sharing is unavailable on this device.'); }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context), c = t.colorScheme;
    return RefreshIndicator(
      onRefresh: () async { final f = loadRooms(); setState(() => roomsFuture=f); await f; },
      child: ListView(physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(18,20,18,112), children: [
          Text('Learn together.', style: t.textTheme.headlineMedium?.copyWith(
            fontWeight: FontWeight.w900, letterSpacing: -1, height: 1.08)),
          const SizedBox(height: 9),
          Text('A shared space to study, teach and grow.',
            style: t.textTheme.bodyLarge?.copyWith(
              color: c.onSurfaceVariant, height: 1.4)),
          const SizedBox(height: 22),
          _Hero(busy: busy, create: createRoom, join: joinRoom),
          const SizedBox(height: 28),
          const _MeetingsPanel(),
          const SizedBox(height: 28),
          Text('Your classrooms', style: t.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: Text('Your classrooms',
              style: t.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900))),
            if (busy) const SizedBox(width:18,height:18,
              child:CircularProgressIndicator(strokeWidth:2))
            else IconButton(onPressed: reload, icon: const Icon(Icons.refresh_rounded)),
          ]),
          const SizedBox(height: 12),
          FutureBuilder<List<Map<String,dynamic>>>(future: roomsFuture,
            builder: (context,s) {
              if (s.connectionState == ConnectionState.waiting)
                return const Padding(padding: EdgeInsets.all(30),
                  child: Center(child:CircularProgressIndicator()));
              if (s.hasError) return _Empty(icon:Icons.cloud_off_rounded,
                title:'Could not load classrooms',
                detail:'Check your connection and pull down to retry.',
                action:TextButton(onPressed:reload,child:const Text('Try again')));
              final rooms = s.data ?? [];
              if (rooms.isEmpty) {
                final signed = db.auth.currentUser != null;
                return _Empty(icon:signed?Icons.school_outlined:Icons.lock_outline,
                  title:signed?'Your learning space is ready':'Your learning space is waiting',
                  detail:signed?'Create a classroom or join one with an invitation code.':
                    'Sign in to see your classrooms, join with a code or create a learning space.');
              }
              return Column(children: rooms.map((r)=>Padding(
                padding:const EdgeInsets.only(bottom:13),
                child:_Room(room:r, like:()=>toggleLike(r),
                  comments:()=>showComments(r), share:()=>shareRoom(r),
                  copy:() async {
                    await Clipboard.setData(ClipboardData(text:r['join_code'] as String));
                    toast('Invitation code copied.');
                  }))).toList());
            }),
        ]));
  }
}

class _Hero extends StatelessWidget {
  const _Hero({required this.busy,required this.create,required this.join});
  final bool busy; final VoidCallback create,join;
  @override
  Widget build(BuildContext context) {
    final c=Theme.of(context).colorScheme;
    return Container(width:double.infinity,padding:const EdgeInsets.all(21),
      decoration:BoxDecoration(borderRadius:BorderRadius.circular(28),
        gradient:LinearGradient(begin:Alignment.topLeft,end:Alignment.bottomRight,
          colors:[c.primary,Color.lerp(c.primary,c.tertiary,.48)!]),
        boxShadow:[BoxShadow(color:c.primary.withValues(alpha:.2),
          blurRadius:25,offset:const Offset(0,11))]),
      child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Container(padding:const EdgeInsets.all(11),
          decoration:BoxDecoration(color:Colors.white.withValues(alpha:.16),
            borderRadius:BorderRadius.circular(16)),
          child:const Icon(Icons.auto_stories_rounded,color:Colors.white,size:27)),
        const SizedBox(height:17),
        const Text('Make learning a team effort',
          style:TextStyle(color:Colors.white,fontSize:22,height:1.15,
            fontWeight:FontWeight.w900)),
        const SizedBox(height:9),
        const Text('Create a classroom, invite classmates and keep useful learning resources together.',
          style:TextStyle(color:Colors.white,height:1.45,fontSize:14)),
        const SizedBox(height:19),
        LayoutBuilder(builder:(context,b) {
          final a=FilledButton.icon(onPressed:busy?null:create,
            style:FilledButton.styleFrom(backgroundColor:Colors.white,
              foregroundColor:c.primary,minimumSize:const Size(0,48)),
            icon:const Icon(Icons.add_rounded),label:const Text('Create classroom'));
          final j=OutlinedButton.icon(onPressed:busy?null:join,
            style:OutlinedButton.styleFrom(foregroundColor:Colors.white,
              side:const BorderSide(color:Colors.white70),minimumSize:const Size(0,48)),
            icon:const Icon(Icons.key_rounded),label:const Text('Join with code'));
          return b.maxWidth>=340?Wrap(spacing:10,runSpacing:10,children:[a,j]):
            Column(crossAxisAlignment:CrossAxisAlignment.stretch,
              children:[a,const SizedBox(height:9),j]);
        }),
      ]));
  }
}

class _Room extends StatelessWidget {
  const _Room({required this.room,required this.like,required this.comments,
    required this.share,required this.copy});
  final Map<String,dynamic> room;
  final VoidCallback like,comments,share;
  final VoidCallback copy;
  @override
  Widget build(BuildContext context) {
    final c=Theme.of(context).colorScheme;
    final liked=room['liked']==true;
    final desc=room['description'] as String? ?? '';
    return Container(padding:const EdgeInsets.fromLTRB(15,16,15,10),
      decoration:BoxDecoration(color:c.surface,borderRadius:BorderRadius.circular(23),
        border:Border.all(color:c.outlineVariant.withValues(alpha:.55)),
        boxShadow:[BoxShadow(color:c.shadow.withValues(alpha:.035),
          blurRadius:15,offset:const Offset(0,5))]),
      child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Container(width:47,height:47,
            decoration:BoxDecoration(color:c.primaryContainer,
              borderRadius:BorderRadius.circular(15)),
            child:Icon(Icons.menu_book_rounded,color:c.onPrimaryContainer)),
          const SizedBox(width:12),
          Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text(room['name'] as String? ?? 'Untitled classroom',
              maxLines:2,overflow:TextOverflow.ellipsis,
              style:const TextStyle(fontSize:16,fontWeight:FontWeight.w800)),
            if(desc.trim().isNotEmpty) ...[
              const SizedBox(height:5),
              Text(desc,maxLines:3,overflow:TextOverflow.ellipsis,
                style:TextStyle(color:c.onSurfaceVariant,height:1.35,fontSize:13)),
            ],
          ])),
          IconButton(tooltip:'Share classroom',onPressed:share,
            icon:const Icon(Icons.ios_share_rounded)),
        ]),
        const SizedBox(height:14),
        InkWell(onTap:copy,borderRadius:BorderRadius.circular(13),
          child:Container(padding:const EdgeInsets.symmetric(horizontal:12,vertical:10),
            decoration:BoxDecoration(color:c.surfaceContainerHighest.withValues(alpha:.65),
              borderRadius:BorderRadius.circular(13)),
            child:Row(children:[
              Icon(Icons.key_rounded,size:17,color:c.primary),
              const SizedBox(width:8),
              Expanded(child:Text('Invite code  '+(room['join_code'] as String? ?? ''),
                style:TextStyle(color:c.onSurface,fontSize:12,fontWeight:FontWeight.w700))),
              Icon(Icons.copy_rounded,size:17,color:c.primary),
            ]))),
        const SizedBox(height:8),
        Divider(height:1,color:c.outlineVariant.withValues(alpha:.55)),
        Row(children:[
          TextButton.icon(onPressed:like,
            style:TextButton.styleFrom(foregroundColor:liked?c.primary:c.onSurfaceVariant,
              padding:const EdgeInsets.symmetric(horizontal:8)),
            icon:Icon(liked?Icons.favorite_rounded:Icons.favorite_border_rounded,size:19),
            label:Text((room['like_count']??0).toString())),
          TextButton.icon(onPressed:comments,
            style:TextButton.styleFrom(foregroundColor:c.onSurfaceVariant,
              padding:const EdgeInsets.symmetric(horizontal:8)),
            icon:const Icon(Icons.mode_comment_outlined,size:18),
            label:Text((room['comment_count']??0).toString())),
          const Spacer(),
          TextButton.icon(onPressed:share,
            style:TextButton.styleFrom(foregroundColor:c.onSurfaceVariant,
              padding:const EdgeInsets.symmetric(horizontal:8)),
            icon:const Icon(Icons.share_outlined,size:18),label:const Text('Share')),
        ]),
      ]));
  }
}

class _Comments extends StatefulWidget {
  const _Comments({required this.db,required this.roomId,required this.roomName,required this.changed});
  final SupabaseClient db;final String roomId,roomName;final VoidCallback changed;
  @override State<_Comments> createState()=>_CommentsState();
}
class _CommentsState extends State<_Comments>{
  final text=TextEditingController();
  late Future<List<Map<String,dynamic>>> future;
  bool sending=false;
  @override void initState(){super.initState();future=load();}
  Future<List<Map<String,dynamic>>> load() async {
    final rows=await widget.db.from('classroom_comments')
      .select('id,user_id,body,created_at,edited_at').eq('classroom_id',widget.roomId).order('created_at');
    return List<Map<String,dynamic>>.from(rows);
  }
  void refresh(){if(mounted)setState(()=>future=load());widget.changed();}
  void note(String s){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(s)));}
  Future<void> send() async {
    final body=text.text.trim(),user=widget.db.auth.currentUser;
    if(body.isEmpty||user==null||sending)return;
    setState(()=>sending=true);
    try{await widget.db.from('classroom_comments').insert({'classroom_id':widget.roomId,'user_id':user.id,'body':body});
      text.clear();refresh();}
    on PostgrestException catch(e){note(e.message);}
    catch(_){note('Comment could not be sent.');}
    finally{if(mounted)setState(()=>sending=false);}
  }
  Future<void> menu(Map<String,dynamic> row) async {
    if(row['user_id']!=widget.db.auth.currentUser?.id)return;
    final choice=await showModalBottomSheet<String>(context:context,showDragHandle:true,
      builder:(c)=>SafeArea(child:Wrap(children:[
        ListTile(leading:const Icon(Icons.edit_outlined),title:const Text('Edit comment'),onTap:()=>Navigator.pop(c,'edit')),
        ListTile(leading:const Icon(Icons.delete_outline,color:Colors.red),title:const Text('Delete comment'),onTap:()=>Navigator.pop(c,'delete')),
      ])));
    if(choice=='edit')await edit(row);
    if(choice=='delete')await delete(row);
  }
  Future<void> edit(Map<String,dynamic> row) async {
    final ctl=TextEditingController(text:row['body'] as String? ?? '');
    final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(
      title:const Text('Edit comment'),content:TextField(controller:ctl,minLines:2,maxLines:5,maxLength:1000),
      actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Cancel')),
        FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Save'))]));
    final body=ctl.text.trim();ctl.dispose();
    if(ok!=true||body.isEmpty)return;
    try{await widget.db.from('classroom_comments').update({'body':body,'edited_at':DateTime.now().toUtc().toIso8601String()})
      .eq('id',row['id'] as String).eq('user_id',widget.db.auth.currentUser!.id);refresh();}
    on PostgrestException catch(e){note(e.message);}
    catch(_){note('Could not update your comment.');}
  }
  Future<void> delete(Map<String,dynamic> row) async {
    final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(
      title:const Text('Delete comment?'),content:const Text('This comment will be removed.'),
      actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Cancel')),
        FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Delete'))]));
    if(ok!=true)return;
    try{await widget.db.from('classroom_comments').delete().eq('id',row['id'] as String)
      .eq('user_id',widget.db.auth.currentUser!.id);refresh();}
    on PostgrestException catch(e){note(e.message);}
    catch(_){note('Could not delete your comment.');}
  }
  @override void dispose(){text.dispose();super.dispose();}
  @override Widget build(BuildContext context){
    final c=Theme.of(context).colorScheme;
    return Padding(padding:EdgeInsets.fromLTRB(18,4,18,MediaQuery.of(context).viewInsets.bottom+16),
      child:SizedBox(height:MediaQuery.of(context).size.height*.68,
        child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text('Classroom discussion',style:Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight:FontWeight.w900)),
          const SizedBox(height:3),Text(widget.roomName,maxLines:1,overflow:TextOverflow.ellipsis,
            style:TextStyle(color:c.onSurfaceVariant,fontSize:13)),
          const SizedBox(height:14),
          Expanded(child:FutureBuilder<List<Map<String,dynamic>>>(future:future,builder:(context,s){
            if(s.connectionState==ConnectionState.waiting)return const Center(child:CircularProgressIndicator());
            if(s.hasError)return Center(child:TextButton(onPressed:refresh,child:const Text('Could not load comments. Retry')));
            final rows=s.data??[];
            if(rows.isEmpty)return Center(child:Column(mainAxisSize:MainAxisSize.min,children:[
              Icon(Icons.forum_outlined,size:38,color:c.onSurfaceVariant),const SizedBox(height:10),
              const Text('Start the discussion',style:TextStyle(fontWeight:FontWeight.w800)),
              Text('Share a question or helpful thought.',style:TextStyle(color:c.onSurfaceVariant))]));
            return ListView.separated(itemCount:rows.length,separatorBuilder:(_,__)=>const SizedBox(height:10),
              itemBuilder:(context,i){final row=rows[i],mine=row['user_id']==widget.db.auth.currentUser?.id;
                return InkWell(onTap:mine?()=>menu(row):null,borderRadius:BorderRadius.circular(15),
                  child:Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
                    CircleAvatar(radius:17,backgroundColor:c.primaryContainer,
                      child:Icon(mine?Icons.person_rounded:Icons.school_rounded,size:17)),
                    const SizedBox(width:9),
                    Expanded(child:Container(padding:const EdgeInsets.all(12),
                      decoration:BoxDecoration(color:c.surfaceContainerHighest.withValues(alpha:.55),borderRadius:BorderRadius.circular(15)),
                      child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                        Row(children:[Expanded(child:Text(mine?'You':'Classroom member',
                          style:const TextStyle(fontWeight:FontWeight.w800,fontSize:12))),
                          if(mine)Icon(Icons.more_horiz_rounded,size:17,color:c.onSurfaceVariant)]),
                        const SizedBox(height:5),Text(row['body'] as String? ?? '',style:const TextStyle(height:1.35)),
                        if(row['edited_at']!=null)Text('Edited',style:TextStyle(fontSize:10,color:c.onSurfaceVariant)),
                      ]))),
                  ]));});
          })),
          const SizedBox(height:12),
          Row(crossAxisAlignment:CrossAxisAlignment.end,children:[
            Expanded(child:TextField(controller:text,minLines:1,maxLines:4,maxLength:1000,
              textCapitalization:TextCapitalization.sentences,
              decoration:InputDecoration(hintText:'Write a comment...',counterText:'',filled:true,
                fillColor:c.surfaceContainerHighest.withValues(alpha:.55),
                border:OutlineInputBorder(borderRadius:BorderRadius.circular(17),borderSide:BorderSide.none)),
              onSubmitted:(_)=>send())),
            const SizedBox(width:8),IconButton.filled(onPressed:sending?null:send,
              tooltip:'Send comment',icon:sending?const SizedBox(width:18,height:18,child:CircularProgressIndicator(strokeWidth:2)):
                const Icon(Icons.send_rounded)),
          ]),
        ])));
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.icon,required this.title,required this.detail,this.action});
  final IconData icon;final String title,detail;final Widget? action;
  @override
  Widget build(BuildContext context){
    final c=Theme.of(context).colorScheme;
    return Container(width:double.infinity,
      padding:const EdgeInsets.symmetric(vertical:30,horizontal:20),
      decoration:BoxDecoration(color:c.surfaceContainerLow,
        borderRadius:BorderRadius.circular(22),
        border:Border.all(color:c.outlineVariant.withValues(alpha:.5))),
      child:Column(children:[
        Icon(icon,size:38,color:c.primary),const SizedBox(height:12),
        Text(title,textAlign:TextAlign.center,
          style:Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight:FontWeight.w800)),
        const SizedBox(height:6),
        Text(detail,textAlign:TextAlign.center,
          style:TextStyle(color:c.onSurfaceVariant,height:1.4)),
        if(action!=null)...[const SizedBox(height:8),action!],
      ]));
  }
}


class _MeetingsPanel extends StatefulWidget {
  const _MeetingsPanel();
  @override State<_MeetingsPanel> createState()=>_MeetingsPanelState();
}
class _MeetingsPanelState extends State<_MeetingsPanel>{
  final db=Supabase.instance.client;
  late Future<List<Map<String,dynamic>>> future;
  bool busy=false;
  @override void initState(){super.initState();future=load();}
  Future<List<Map<String,dynamic>>> load() async {
    if(db.auth.currentUser==null)return [];
    final rows=await db.from('study_meetings')
      .select('id,title,agenda,starts_at,meeting_url,host_id')
      .gte('starts_at',DateTime.now().toUtc().toIso8601String())
      .order('starts_at').limit(25);
    return List<Map<String,dynamic>>.from(rows);
  }
  void reload(){if(mounted)setState(()=>future=load());}
  void note(String s){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(s)));}
  Future<void> create() async {
    if(db.auth.currentUser==null){
      await showModalBottomSheet<void>(context:context,isScrollControlled:true,useSafeArea:true,
        showDragHandle:true,builder:(_)=>const AuthScreen());
      if(db.auth.currentUser==null)return;
    }
    final title=TextEditingController(),agenda=TextEditingController(),url=TextEditingController();
    DateTime starts=DateTime.now().add(const Duration(hours:1));
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,setDialog)=>AlertDialog(
      title:const Text('Schedule a study meeting'),
      content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
        TextField(controller:title,maxLength:120,decoration:const InputDecoration(labelText:'Meeting title')),
        TextField(controller:agenda,maxLength:1000,maxLines:3,decoration:const InputDecoration(labelText:'Agenda (optional)')),
        TextField(controller:url,keyboardType:TextInputType.url,decoration:const InputDecoration(labelText:'Meeting link (optional)')),
        OutlinedButton.icon(onPressed:() async {
          final d=await showDatePicker(context:ctx,initialDate:starts,minDate:DateTime.now(),
            firstDate:DateTime.now(),lastDate:DateTime.now().add(const Duration(days:365)));
          if(d==null)return;
          final tm=await showTimePicker(context:ctx,initialTime:TimeOfDay.fromDateTime(starts));
          if(tm!=null)setDialog(()=>starts=DateTime(d.year,d.month,d.day,tm.hour,tm.minute));
        },icon:const Icon(Icons.calendar_month_rounded),
          label:Text('${MaterialLocalizations.of(ctx).formatFullDate(starts)} · ${TimeOfDay.fromDateTime(starts).format(ctx)}')),
      ])),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),
        FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Schedule'))],
    )));
    if(ok==true&&title.text.trim().length>=3){
      setState(()=>busy=true);
      try{
        await db.from('study_meetings').insert({'host_id':db.auth.currentUser!.id,
          'title':title.text.trim(),'agenda':agenda.text.trim(),
          'starts_at':starts.toUtc().toIso8601String(),
          'meeting_url':url.text.trim().isEmpty?null:url.text.trim()});
        reload();note('Study meeting scheduled.');
      }on PostgrestException catch(e){note(e.message);}
      catch(_){note('Could not schedule the meeting.');}
      finally{if(mounted)setState(()=>busy=false);}
    }
    title.dispose();agenda.dispose();url.dispose();
  }
  Future<void> open(Map<String,dynamic> row) async {
    final raw=(row['meeting_url'] as String?)?.trim()??'';
    final uri=Uri.tryParse(raw);
    if(uri==null||!['https','http'].contains(uri.scheme)){note('The host has not added a valid meeting link.');return;}
    try{if(!await launchUrl(uri,mode:LaunchMode.externalApplication))note('Could not open the meeting link.');}
    catch(_){note('Could not open the meeting link.');}
  }
  @override Widget build(BuildContext context){
    final c=Theme.of(context).colorScheme;
    return Container(padding:const EdgeInsets.all(16),
      decoration:BoxDecoration(color:c.surface,borderRadius:BorderRadius.circular(22),
        border:Border.all(color:c.outlineVariant.withValues(alpha:.55))),
      child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Row(children:[
          Container(width:42,height:42,decoration:BoxDecoration(color:c.secondaryContainer,borderRadius:BorderRadius.circular(14)),
            child:Icon(Icons.video_call_rounded,color:c.onSecondaryContainer)),
          const SizedBox(width:10),
          const Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text('Study meetings',style:TextStyle(fontWeight:FontWeight.w900,fontSize:16)),
            Text('Plan a focused session and meet live.',style:TextStyle(fontSize:11)),
          ])),
          FilledButton.tonalIcon(onPressed:busy?null:create,icon:const Icon(Icons.add_rounded,size:18),label:const Text('Schedule')),
        ]),
        const SizedBox(height:12),
        FutureBuilder<List<Map<String,dynamic>>>(future:future,builder:(context,s){
          if(s.connectionState==ConnectionState.waiting)return const Padding(padding:EdgeInsets.all(12),
            child:Center(child:SizedBox(width:20,height:20,child:CircularProgressIndicator(strokeWidth:2))));
          if(s.hasError)return TextButton(onPressed:reload,child:const Text('Could not load meetings · Retry'));
          final rows=s.data??[];
          if(rows.isEmpty)return Text('No upcoming meetings yet. Create one and add your meeting link.',
            style:TextStyle(color:c.onSurfaceVariant,height:1.4,fontSize:13));
          return Column(children:rows.map((row){
            final when=DateTime.tryParse(row['starts_at'] as String? ?? '')?.toLocal();
            final url=(row['meeting_url'] as String?)?.trim()??'';
            return Container(margin:const EdgeInsets.only(top:8),padding:const EdgeInsets.all(12),
              decoration:BoxDecoration(color:c.surfaceContainerLow,borderRadius:BorderRadius.circular(16)),
              child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                Text(row['title'] as String? ?? 'Study meeting',style:const TextStyle(fontWeight:FontWeight.w800)),
                if((row['agenda'] as String? ?? '').isNotEmpty)Padding(padding:const EdgeInsets.only(top:4),
                  child:Text(row['agenda'] as String,maxLines:2,overflow:TextOverflow.ellipsis,
                    style:TextStyle(color:c.onSurfaceVariant,fontSize:12))),
                Row(children:[
                  Icon(Icons.schedule_rounded,size:15,color:c.primary),const SizedBox(width:5),
                  Expanded(child:Text(when==null?'Time unavailable':'${MaterialLocalizations.of(context).formatMediumDate(when)} · ${TimeOfDay.fromDateTime(when).format(context)}',
                    style:TextStyle(fontSize:12,color:c.onSurfaceVariant))),
                  TextButton.icon(onPressed:()=>open(row),
                    icon:Icon(url.isEmpty?Icons.link_off_rounded:Icons.video_camera_front_rounded,size:17),
                    label:Text(url.isEmpty?'No link':'Join')),
                ]),
              ]));
          }).toList());
        }),
      ]));
  }
}
