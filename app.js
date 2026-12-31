const $ = id => document.getElementById(id);
const labels = {doors:"الأبواب",accessories:"إكسسوارات الأبواب",panels:"ألواح الساندوتش بانل",spares:"قطع الغيار",other:"أخرى"};
const doorLabels = {hinged:"مفصلي · Hinged",sliding:"سحاب · Sliding",swing:"مروحة · Swing",service:"خدمة · Service"};
let db, items=[], isAdmin=false, pendingDelete=null;

function date(v){return v?new Date(v).toLocaleString("ar-SA",{dateStyle:"short",timeStyle:"short"}):"—"}
function esc(s){return String(s??"").replace(/[&<>"']/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[c]))}
function msg(id,s){$(id).textContent=s}
function show(id){$(id).showModal()}
function close(id){$(id).close()}
function setStatus(s,ok=true){$("connectionStatus").textContent=s;$("connectionStatus").className="status "+(ok?"ok":"bad")}

async function init(){
  if(!window.IDIF_CONFIG || window.IDIF_CONFIG.SUPABASE_URL.includes("YOUR-PROJECT")){
    setStatus("يلزم إعداد قاعدة البيانات",false);$("inventoryBody").innerHTML='<tr><td colspan="7" class="empty">أكمل إعداد Supabase حسب ملف README_AR.md لعرض المخزون.</td></tr>';return;
  }
  db=window.supabase.createClient(IDIF_CONFIG.SUPABASE_URL,IDIF_CONFIG.SUPABASE_ANON_KEY);
  const {data:{session}}=await db.auth.getSession(); setAdmin(!!session);
  db.auth.onAuthStateChange((_event,session)=>setAdmin(!!session));
  await loadAll();
  db.channel("stock-live").on("postgres_changes",{event:"*",schema:"public",table:"stock_items"},loadAll).on("postgres_changes",{event:"*",schema:"public",table:"stock_movements"},loadHistory).subscribe();
}
function setAdmin(v){isAdmin=v;$("adminPanel").classList.toggle("hidden",!v);$("loginOpen").classList.toggle("hidden",v);$("logout").classList.toggle("hidden",!v);document.querySelectorAll(".admin-col").forEach(x=>x.classList.toggle("hidden",!v));render()}
async function loadAll(){if(!db)return;setStatus("متصل");const {data,error}=await db.from("stock_items").select("*").order("name");if(error){setStatus("تعذر تحميل البيانات",false);console.error(error);return}items=data||[];render();loadHistory()}
function render(){
  const q=($("search")?.value||"").trim().toLowerCase(),cat=$("categoryFilter")?.value||"";
  const filtered=items.filter(x=>(!cat||x.category===cat)&&(!q||`${x.name} ${x.code||""} ${doorLabels[x.door_type]||""} ${x.width_mm||""} ${x.height_mm||""} ${x.notes||""}`.toLowerCase().includes(q)));
  $("itemCount").textContent=items.length;$("totalQty").textContent=items.reduce((a,x)=>a+Number(x.quantity),0).toLocaleString("en-US");
  $("lastUpdate").textContent=items.length?date(items.reduce((a,x)=>new Date(x.updated_at)>new Date(a)?x.updated_at:a,items[0].updated_at)):"—";
  $("resultCount").textContent=`${filtered.length} صنف`;
  $("inventoryBody").innerHTML=filtered.map(x=>`<tr><td data-label="الصنف"><strong>${esc(x.name)}</strong>${x.door_type?`<div class="muted">${doorLabels[x.door_type]||""} · ${x.width_mm||"—"} × ${x.height_mm||"—"} mm</div>`:""}${x.notes?`<div class="muted">${esc(x.notes)}</div>`:""}</td><td data-label="الكود">${esc(x.code||"—")}</td><td data-label="التصنيف">${labels[x.category]||"أخرى"}</td><td data-label="الكمية" class="qty">${Number(x.quantity).toLocaleString("en-US")}</td><td data-label="الوحدة">${esc(x.unit)}</td><td data-label="آخر تحديث">${date(x.updated_at)}</td><td data-label="إجراءات" class="${isAdmin?"":"hidden"}"><div class="row-actions"><button class="small-btn" data-stock="${x.id}">＋ / −</button><button class="small-btn" data-edit="${x.id}">تعديل</button><button class="small-btn" data-delete="${x.id}">حذف</button></div></td></tr>`).join("")||'<tr><td colspan="7" class="empty">لا توجد أصناف مطابقة.</td></tr>';
}
async function loadHistory(){if(!db)return;const {data,error}=await db.from("stock_movements").select("*,stock_items(name)").order("created_at",{ascending:false}).limit(30);if(error){console.error(error);return}$("historyBody").innerHTML=(data||[]).map(m=>`<tr><td data-label="التاريخ">${date(m.created_at)}</td><td data-label="الصنف">${esc(m.stock_items?.name||"صنف محذوف")}</td><td data-label="الحركة">${({in:"إضافة",out:"صرف",set:"تعديل رصيد",create:"رصيد افتتاحي",delete:"حذف"})[m.movement_type]||m.movement_type}</td><td data-label="الكمية">${Number(m.quantity).toLocaleString("en-US")}</td><td data-label="الرصيد بعد الحركة">${m.balance_after==null?"—":Number(m.balance_after).toLocaleString("en-US")}</td><td data-label="ملاحظات">${esc(m.note||"—")}</td></tr>`).join("")||'<tr><td colspan="6" class="empty">لا توجد حركات مسجلة.</td></tr>'}
$("search").addEventListener("input",render);$("categoryFilter").addEventListener("change",render);$("refresh").onclick=loadAll;
$("loginOpen").onclick=()=>show("loginDialog");$("logout").onclick=async()=>{await db.auth.signOut();setAdmin(false)};
document.querySelectorAll("[data-close]").forEach(b=>b.onclick=()=>close(b.dataset.close));
$("loginForm").onsubmit=async e=>{e.preventDefault();msg("loginError","");const {error}=await db.auth.signInWithPassword({email:$("email").value,password:$("password").value});if(error)msg("loginError","تعذر تسجيل الدخول: "+error.message);else close("loginDialog")};
function toggleDoorFields(){
 const isDoor=$("itemCategory").value==="doors";
 $("doorFields").classList.toggle("hidden",!isDoor);
 $("itemNameWrap").classList.toggle("hidden",isDoor);
 $("itemUnitWrap").classList.toggle("hidden",isDoor);
 // لا تجعل الحقول المخفية إجبارية؛ وإلا سيمنع المتصفح إرسال النموذج.
 $("itemName").required=!isDoor;
 $("itemUnit").required=!isDoor;
 $("doorWidth").required=isDoor;
 $("doorHeight").required=isDoor;
 if(isDoor)$("itemUnit").value="قطعة";
}
$("itemCategory").addEventListener("change",toggleDoorFields);
$("addOpen").onclick=()=>{ $("itemForm").reset();$("itemId").value="";$("initialQtyWrap").classList.remove("hidden");$("itemCategory").value="doors";toggleDoorFields();$("itemUnit").value="قطعة";$("itemDialogTitle").textContent="إضافة صنف جديد";msg("itemError","");show("itemDialog")};
$("inventoryBody").onclick=async e=>{
 const b=e.target.closest("button");if(!b)return;const x=items.find(i=>i.id===b.dataset.stock||i.id===b.dataset.edit||i.id===b.dataset.delete);if(!x)return;
 if(b.dataset.stock){$("stockItemId").value=x.id;$("stockItemName").textContent=`${x.name} · الرصيد الحالي: ${x.quantity} ${x.unit}`;$("stockQty").value="";$("stockNote").value="";msg("stockError","");show("stockDialog")}
 if(b.dataset.edit){$("itemForm").reset();$("itemId").value=x.id;$("itemName").value=x.name;$("itemCode").value=x.code||"";$("itemCategory").value=x.category;$("itemUnit").value=x.unit;$("itemNotes").value=x.notes||"";$("itemCategory").value=x.category;$("doorType").value=x.door_type||"hinged";$("doorWidth").value=x.width_mm||"";$("doorHeight").value=x.height_mm||"";toggleDoorFields();$("initialQtyWrap").classList.add("hidden");$("itemDialogTitle").textContent="تعديل بيانات الصنف";msg("itemError","");show("itemDialog")}
 if(b.dataset.delete){pendingDelete=x;$("confirmText").textContent=`هل تريد حذف "${x.name}"؟ سيتم الاحتفاظ بسجل الحركات.`;show("confirmDialog")}
};
$("itemForm").onsubmit=async e=>{
 e.preventDefault();msg("itemError","");
 const id=$("itemId").value,category=$("itemCategory").value,isDoor=category==="doors";
 const doorType=isDoor?$("doorType").value:null;
 const width=isDoor?Number($("doorWidth").value):null;
 const height=isDoor?Number($("doorHeight").value):null;
 if(isDoor&&(!width||!height||width<=0||height<=0||!Number.isInteger(width)||!Number.isInteger(height))){
   msg("itemError","من فضلك أدخل العرض والارتفاع بالمليمتر كأرقام صحيحة أكبر من صفر.");return;
 }
 const generatedName=isDoor?`${doorLabels[doorType]} · ${width} × ${height} mm`:$("itemName").value.trim();
 const payload={p_name:generatedName,p_code:$("itemCode").value.trim()||null,p_category:category,p_unit:isDoor?"قطعة":$("itemUnit").value.trim(),p_notes:$("itemNotes").value.trim()||null,p_door_type:doorType,p_width_mm:width,p_height_mm:height};
 let result;
 if(id)result=await db.rpc("admin_update_stock_item",{p_id:id,...payload});
 else result=await db.rpc("admin_create_stock_item",{...payload,p_initial_quantity:Number($("initialQty").value)});
 if(result.error){msg("itemError",result.error.message);return}
 close("itemDialog");await loadAll();
};
$("stockForm").onsubmit=async e=>{e.preventDefault();msg("stockError","");const {data,error}=await db.rpc("admin_adjust_stock",{p_id:$("stockItemId").value,p_movement_type:$("movementType").value,p_quantity:Number($("stockQty").value),p_note:$("stockNote").value.trim()||null});if(error){msg("stockError",error.message);return}close("stockDialog");await loadAll()};
$("confirmDelete").onclick=async e=>{e.preventDefault();if(!pendingDelete)return;const {error}=await db.rpc("admin_delete_stock_item",{p_id:pendingDelete.id});if(error){alert(error.message);return}pendingDelete=null;close("confirmDialog");await loadAll()};
init();