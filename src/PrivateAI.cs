using System;
using System.Drawing;
using System.Diagnostics;
using System.IO;
using System.IO.MemoryMappedFiles;
using System.Net.NetworkInformation;
using System.Linq;
using System.Threading;
using System.Windows.Forms;
using System.Runtime.InteropServices;

using System.Threading.Tasks;

[assembly: System.Reflection.AssemblyVersion("1.3.0.3")]
sealed class PrivateAI : ApplicationContext {
    const string Title="Private AI 1.3 dev4";
    const string Base=@"D:\private-ai-workstation\webui08\";
    readonly string folder=Path.Combine(AppDomain.CurrentDomain.BaseDirectory,"AI-08");
    readonly string pwsh=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles),"PowerShell","7","pwsh.exe");
    readonly NotifyIcon tray=new NotifyIcon();
    readonly ContextMenuStrip menu=new ContextMenuStrip();
    readonly System.Windows.Forms.Timer timer=new System.Windows.Forms.Timer {Interval=750};
    static readonly string[] profiles={"Fast","Standard","Long","Extended","Advanced","Ultra"};
    static readonly string[] capacities={"8,192","16,384","32,768","65,536","98,304","131,072"};
    readonly ToolStripMenuItem[] choices=new ToolStripMenuItem[profiles.Length];
    string profile="Long", state="Idle · AI is off in this app", details="";
    ToolStripMenuItem head,start,open,stop,select,plan,install,gpu,quit,thinkingItem;
    bool thinking;
    string SessionArgs { get {return "-Profile "+profile+(thinking?" -Thinking":"");} }
    Process session,setup;
    MemoryMappedFile resultMap;
    EventWaitHandle cancel,ready,recovered,canceled,openRequest;
    bool operatorRequested,stopping,started,exiting,openWhenReady;
    Icon[] icons;
    [DllImport("user32.dll")] static extern bool DestroyIcon(IntPtr h);
    static Icon Dot(Color color) {
        using(var b=new Bitmap(32,32)) using(var g=Graphics.FromImage(b)) using(var brush=new SolidBrush(color)) {
            g.SmoothingMode=System.Drawing.Drawing2D.SmoothingMode.AntiAlias;
            g.FillEllipse(Brushes.MidnightBlue,0,0,32,32);
            using(var pen=new Pen(brush,4)) {
                g.DrawArc(pen,6,6,20,20,-55,290);
                g.DrawLine(pen,16,3,16,16);
            }
            var h=b.GetHicon();
            try {return (Icon)Icon.FromHandle(h).Clone();} finally {DestroyIcon(h);}
        }
    }
    static void Info(string s) {MessageBox.Show(s,Title,MessageBoxButtons.OK,MessageBoxIcon.Information);}
    static bool Confirm(string s) {return MessageBox.Show(s,Title,MessageBoxButtons.YesNo,MessageBoxIcon.Question,MessageBoxDefaultButton.Button2)==DialogResult.Yes;}
    ToolStripMenuItem Item(string title,Action click) {
        var i=new ToolStripMenuItem(title);
        i.Click+=(s,e)=>{try {click();} catch(Exception ex){Info(ex.Message);}};
        menu.Items.Add(i);return i;
    }
    void ShowState(string s,int icon,bool announce=true) {
        state=s;tray.Icon=icons[icon];tray.Text=Title+" · "+s; head.Text=s; Refresh();
        if(announce) tray.ShowBalloonTip(4000,Title,s,ToolTipIcon.Info);
    }
    bool Installed {get {return File.Exists(Base+"installed.txt");}}
    bool Live {get {return session!=null && !session.HasExited && !stopping && ready.WaitOne(0);}}
    string Label {get {return profile+" · "+capacities[Array.IndexOf(profiles,profile)];}}
    void Refresh() {
        bool idle=session==null && setup==null;
        if(idle) {
            try {
                if(Ports()!="") {idle=false;head.Text="Port busy · read only";}
                else head.Text=state;
            } catch {idle=false;head.Text="Ports unknown · read only";}
        }
        bool installed=Installed;
        start.Available=idle && installed; select.Available=idle && installed;
        thinkingItem.Available=installed;
        thinkingItem.Enabled=idle;
        thinkingItem.Text="Thinking  ·  "+(thinking?"On":"Off");
        thinkingItem.Checked=thinking;
        open.Available=(idle && installed) || Live;
        open.Text=idle?"Start AI and open chat":"Open chat";
        stop.Available=session!=null && !stopping;
        stop.Text=started?"Stop AI for gaming":"Cancel startup";
        quit.Available=setup==null;
        plan.Available=idle;install.Available=idle && !installed;
        plan.Text=Installed?"Check readiness":"Check installation requirements";
        start.Text="Start AI  ·  "+Label;
        select.Text="Profile  ·  "+profile;
        for(int i=0;i<profiles.Length;i++) choices[i].Checked=profile==profiles[i];
    }
    static string Ports() {
        var ports=IPGlobalProperties.GetIPGlobalProperties().GetActiveTcpListeners().Where(e=>e.Port==18089 || e.Port==18090).Select(e=>e.Port).Distinct().ToArray();
        return ports.Length==0?"":"Listening on TCP port(s) "+string.Join(", ",ports);
    }
    Process Launch(string script,string args,bool visible,bool keep,string id) {
        if(!File.Exists(pwsh)) throw new Exception("PowerShell 7 x64 is required at "+pwsh);
        if(script=="Start-PrivateAI" && (!File.Exists(Path.Combine(folder,"Session.ps1")) ||
            !File.Exists(Path.Combine(folder,"Diagnostics.ps1")) || !File.Exists(Path.Combine(folder,"SessionJob.cs"))))
            throw new Exception("Use the complete AI-08 folder from version 1.3.0-dev4.");
        string file=Path.Combine(folder,script+".ps1");
        if(!File.Exists(file)) throw new Exception("Extract the AI-08 folder next to PrivateAI.exe.");
        var psi=new ProcessStartInfo(pwsh,"-NoLogo -NoProfile "+(keep?"-NoExit ":"")+"-File \""+file+"\" "+args) {
            WorkingDirectory=folder,UseShellExecute=false,CreateNoWindow=!visible
        };
        psi.EnvironmentVariables.Remove("PAW_TRAY_ID");
        if(id!=null) {psi.EnvironmentVariables["PAW_TRAY_ID"]=id;psi.EnvironmentVariables["PAW_TRAY_PID"]=Process.GetCurrentProcess().Id.ToString();}
        return Process.Start(psi);
    }
    void Check(bool apply) {
        if(session!=null || setup!=null || (apply && Installed))return;
        if(apply && !Confirm("Download and install Open WebUI on drive D?\nConfirm that NSM research is paused. Close the installer window when finished."))return;
        setup=Launch(Installed?"Start-PrivateAI":"Install-WebUI",apply?"-Apply -ResearchIdle":Installed?SessionArgs:"",true,true,null);
        ShowState("Close PowerShell when finished",1,false);
        timer.Start();
    }
    EventWaitHandle Signal(string id,string name) {
        return new EventWaitHandle(false,EventResetMode.ManualReset,@"Local\PAW08-"+id+"-"+name);
    }
    internal static string ReadResult(MemoryMappedFile map) {
        try {
            using(var view=map.CreateViewAccessor(0,1024,MemoryMappedFileAccess.Read)) {
                int count=view.ReadInt32(0);
                if(count>0 && count<=1020) {
                    var bytes=new byte[count];
                    view.ReadArray(4,bytes,0,count);
                    return System.Text.Encoding.ASCII.GetString(bytes);
                }
            }
        } catch { }
        return "Controller report unavailable.";
    }
    void Release() {
        if(resultMap!=null) resultMap.Dispose();
        resultMap=null;
        foreach(var ev in new[]{ready,cancel,recovered,canceled,openRequest}) if(ev!=null)ev.Dispose();
        ready=cancel=recovered=canceled=openRequest=null;
    }
    void Start(bool withChat) {
        if(session!=null || setup!=null || !Installed)return;
        var ports=Ports();if(ports!=""){Info(ports+". Check the active session. Other apps were left running.");return;}
        bool first=!File.Exists(Base+"account.ok");
        if(!Confirm((profile=="Ultra"?"Experimental 128K. Limited GPU headroom. Monitor VRAM during chat.\n\n":"")+"The "+profile+" profile uses GPU memory until the session stops.\n\n"+(first?"Set your password in PowerShell on first launch.\n\n":"")+"Will NSM research stay paused throughout this AI session?"))return;
        string id=Guid.NewGuid().ToString("N");
        try {
            resultMap=MemoryMappedFile.CreateNew(@"Local\PAW08-"+id+"-dev4",1024);
            openRequest=Signal(id,"open");
            canceled=Signal(id,"canceled");cancel=Signal(id,"stop");ready=Signal(id,"ready");recovered=Signal(id,"free");
            session=Launch("Start-PrivateAI","-Apply -ResearchIdle "+SessionArgs,first,false,id);
        } catch {Release();throw;}
        operatorRequested=started=stopping=false;openWhenReady=withChat;details="";
        ShowState(first?"Starting · set password in PowerShell":"Starting · "+profile,1);
        timer.Start();
    }
    void Stop() {
        if(session==null || stopping)return;
        operatorRequested=true;stopping=true;cancel.Set();ShowState("Stopping · checking VRAM",1);
    }
    void Browser() {
        if(!Live){Info(state+"\n"+details);return;}
        // The controller rechecks both listener PIDs before opening the URL.
        openRequest.Set();
    }
    internal static bool SuccessfulStop(bool requested,int code,bool clean) {
        return requested && code==0 && clean;
    }
    void Tick() {
        if(setup!=null){
            if(!setup.HasExited)return;
            setup.Dispose();setup=null;timer.Stop();ShowState(Installed?"Idle · AI is off in this app":"Installation required",0,false);return;
        }
        if(session==null)return;
        if(!session.HasExited) {
            if(Live && !started){
                started=true;ShowState("Chat ready · "+Label,2);
                if(openWhenReady){openWhenReady=false;Browser();}
            }
            else if(started && !stopping && !Live){stopping=true;ShowState("Ending session",1,false);}
            return;
        }
        timer.Stop();
        bool clean=recovered.WaitOne(0);
        bool skipped=canceled.WaitOne(0);
        int code=session.ExitCode;
        string report=ReadResult(resultMap);
        session.Dispose();session=null;Release();
        bool portsFree=false;
        try {portsFree=Ports()=="";}catch{}
        clean=clean && portsFree;
        if(!portsFree) report+="\nTray port check failed.";
        details="Controller exit code "+code+"\n"+report;
        bool ok=SuccessfulStop(operatorRequested,code,clean);
        if(operatorRequested && skipped && code==0) {
            details="No engine was launched.";
            ShowState("Startup canceled",0);
            if(exiting) ExitThread();
            exiting=false;
            return;
        }
        bool timeout=portsFree && report.Contains("WEBUI_STOPPED") && report.Contains("VRAM_RECOVERY_TIMEOUT") && report.Contains("ENGINE_STOPPED")
            && report.Contains("JOB_EMPTY") && report.Contains("PORTS_FREE") && report.Contains("OPERATOR_STOP");
        ShowState(ok?"AI stopped · VRAM recovered":timeout?"AI stopped · VRAM unconfirmed":"Check session and GPU",ok?0:3);
        if(!ok) Info(details+"\nKeep research paused. Check GPU and ports.");
        if(exiting && ok) ExitThread();
        exiting=false;
    }
    async void Status() {
        gpu.Enabled=false;
        try {
            var answer=await Task.Run(()=>{
                var ports=Ports();
                var path=new[]{Path.Combine(Environment.SystemDirectory,"nvidia-smi.exe"),Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles),@"NVIDIA Corporation\NVSMI\nvidia-smi.exe")}.FirstOrDefault(File.Exists);
                string stats="NVIDIA data unavailable";
                if(path!=null)using(var p=Process.Start(new ProcessStartInfo(path,"--query-gpu=memory.free,memory.total,utilization.gpu,temperature.gpu,power.draw --format=csv,noheader,nounits"){UseShellExecute=false,CreateNoWindow=true,RedirectStandardOutput=true})){
                    if(p.WaitForExit(4000) && p.ExitCode==0) {
                        var v=p.StandardOutput.ReadToEnd().Trim().Split(',').Select(x=>x.Trim()).ToArray();
                        if(v.Length==5)stats="Free VRAM   "+v[0]+" / "+v[1]+" MiB\nGPU   "+v[2]+" %     "+v[3]+" °C     "+v[4]+" W";
                    }
                }
                return (ports==""?"Ports 18089 and 18090 are free":ports)+"\n\n"+stats;
            });
            Info(state+"\n"+details+"\n"+answer+"\n\nReadings cover the entire GPU. Verify NSM status separately.");
        }catch(Exception e){Info(e.Message);}finally{gpu.Enabled=true;}
    }
    PrivateAI() {
        icons=new[]{Dot(Color.WhiteSmoke),Dot(Color.Gold),Dot(Color.MediumSpringGreen),Dot(Color.Salmon)};
        try {
            string saved=Microsoft.Win32.Registry.GetValue(@"HKEY_CURRENT_USER\Software\PrivateAITray","LastProfile",null) as string;
            if(Array.IndexOf(profiles,saved)>=0)profile=saved;
        }catch{}
        menu.Font=new Font("Segoe UI",10);menu.ShowImageMargin=true;
        head=Item("",Status);
        menu.Items.Add(new ToolStripSeparator());
        start=Item("Start AI",()=>Start(false));open=Item("Open chat",()=>{if(session==null)Start(true);else Browser();});
        select=Item("Profile",()=>{});
        thinkingItem=Item("Thinking",()=>{if(session==null && setup==null){thinking=!thinking;Refresh();}});
        for(int i=0;i<profiles.Length;i++){
            int n=i;
            choices[n]=new ToolStripMenuItem(profiles[n]+"   ·   "+capacities[n]+" tokens"+(profiles[n]=="Ultra"?" (experimental)":""));
            choices[n].Click+=(s,e)=>{profile=profiles[n];Refresh();
                try { Microsoft.Win32.Registry.SetValue(@"HKEY_CURRENT_USER\Software\PrivateAITray","LastProfile",profile); }
                catch {Info("Profile selected for this session only.");}};
            select.DropDownItems.Add(choices[n]);
        }
        stop=Item("Stop AI for gaming",Stop);
        menu.Items.Add(new ToolStripSeparator());
        gpu=Item("GPU and port status",Status);
        Item("Check active context",()=>Launch("Check-Context","",true,true,null));
        plan=Item("Check",()=>Check(false));install=Item("Install Open WebUI…",()=>Check(true));
        menu.Items.Add(new ToolStripSeparator());
        quit=Item("Exit",()=>{
            if(setup!=null)return;
            if(session==null){ExitThread();return;}
            if(Confirm("Stop the AI session and exit Private AI?")){exiting=true;Stop();}
        });
        timer.Tick+=(s,e)=>Tick();
        tray.ContextMenuStrip=menu;
        menu.Opening+=(s,e)=>Refresh();
        tray.MouseClick+=(s,e)=>{if(e.Button==MouseButtons.Left)menu.Show(Cursor.Position);};
        tray.BalloonTipClicked+=(s,e)=>{if(Live)Browser();};
        ShowState(Installed?"Idle · AI is off in this app":"Installation required",0,false);
        tray.Visible=true;
        tray.ShowBalloonTip(4000,Title,"Click the power icon near the clock to open the menu.",ToolTipIcon.Info);
    }
    protected override void ExitThreadCore() {
        timer.Dispose();tray.Visible=false;tray.Dispose();menu.Dispose();
        foreach(var icon in icons) icon.Dispose();
        base.ExitThreadCore();
    }
    [STAThread] static void Main(){
        bool first;
        using(var guard=new Mutex(true,@"Local\PrivateAITray08",out first)){
            if(!first){Info("Private AI is already running. Check the hidden icons near the clock.");return;}
            Application.EnableVisualStyles();Application.SetCompatibleTextRenderingDefault(false);
            Application.Run(new PrivateAI());
        }
    }
}
