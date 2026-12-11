import { createClient } from "npm:@supabase/supabase-js@2";
Deno.serve(async(request:Request)=>{
 if(request.method!=="POST")return Response.json({error:"method_not_allowed"},{status:405});
 const authorization=request.headers.get("Authorization")??"";
 if(!authorization.startsWith("Bearer "))return Response.json({error:"unauthorized"},{status:401});
 const admin=createClient(Deno.env.get("SUPABASE_URL")!,Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,{auth:{persistSession:false,autoRefreshToken:false}});
 const jwt=authorization.slice(7),{data:{user},error}=await admin.auth.getUser(jwt);
 if(error||!user)return Response.json({error:"unauthorized"},{status:401});
 let recentPassword=false;
 try{
  const claims=JSON.parse(atob(jwt.split(".")[1].replace(/-/g,"+").replace(/_/g,"/")));
  recentPassword=Array.isArray(claims.amr)&&claims.amr.some((m:{method?:string;timestamp?:number})=>
   m.method==="password"&&typeof m.timestamp==="number"&&Date.now()/1000-m.timestamp<=300&&m.timestamp<=Date.now()/1000+60);
 }catch{}
 if(!recentPassword)return Response.json({error:"reauthenticate"},{status:403});
 const result=await admin.auth.admin.deleteUser(user.id);
 if(result.error)return Response.json({error:"deletion_failed"},{status:503});
 return Response.json({ok:true});
});
