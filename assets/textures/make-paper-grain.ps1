param([string]$In, [string]$Out, [int]$Radius = 20)
Add-Type -AssemblyName System.Drawing
Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition @"
using System; using System.Drawing; using System.Drawing.Imaging; using System.Runtime.InteropServices;
public static class Grain {
  static double[] BoxWrap(double[] a, int w, int h, int r, bool horiz) {
    var o = new double[a.Length]; int n = 2*r+1;
    if (horiz) for (int y=0;y<h;y++){ double s=0; for(int k=-r;k<=r;k++) s+=a[y*w+((k%w)+w)%w];
      for(int x=0;x<w;x++){ o[y*w+x]=s/n; s+=a[y*w+(x+r+1)%w]-a[y*w+((x-r)%w+w)%w]; } }
    else for (int x=0;x<w;x++){ double s=0; for(int k=-r;k<=r;k++) s+=a[(((k%h)+h)%h)*w+x];
      for(int y=0;y<h;y++){ o[y*w+x]=s/n; s+=a[((y+r+1)%h)*w+x]-a[(((y-r)%h+h)%h)*w+x]; } }
    return o;
  }
  public static string Run(string inp, string outp, int r) {
    var bmp = new Bitmap(inp); int w=bmp.Width, h=bmp.Height;
    var bd = bmp.LockBits(new Rectangle(0,0,w,h), ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
    var px = new byte[bd.Stride*h]; Marshal.Copy(bd.Scan0, px, 0, px.Length); bmp.UnlockBits(bd); int st=bd.Stride; bmp.Dispose();
    var a = new double[w*h]; double mean=0;
    for(int y=0;y<h;y++) for(int x=0;x<w;x++){ a[y*w+x]=px[y*st+x*4+3]; mean+=a[y*w+x]; } mean/=w*h;
    // seam check on original: wrap-edge diff vs interior neighbour diff
    double seamX=0, inX=0, seamY=0, inY=0;
    for(int y=0;y<h;y++){ seamX+=Math.Abs(a[y*w]-a[y*w+w-1]); inX+=Math.Abs(a[y*w+w/2]-a[y*w+w/2-1]); }
    for(int x=0;x<w;x++){ seamY+=Math.Abs(a[x]-a[(h-1)*w+x]); inY+=Math.Abs(a[(h/2)*w+x]-a[(h/2-1)*w+x]); }
    // low-pass: 3x box blur each axis (~gaussian), wrap-around so result stays tileable
    var lo = a; for(int i=0;i<3;i++){ lo=BoxWrap(lo,w,h,r,true); lo=BoxWrap(lo,w,h,r,false); }
    var d = new double[w*h]; double lmin=1e9, lmax=-1e9;
    for(int k=0;k<w*h;k++){ d[k]=a[k]-lo[k]; lmin=Math.Min(lmin,lo[k]); lmax=Math.Max(lmax,lo[k]); }
    // variance-preserving seam cross-fade on both axes: near an edge, swap to a half-offset copy
    // (cos/sin weights keep grain strength constant through the blend, so no faded band)
    int B = 48;
    var dx = new double[w*h];
    for(int y=0;y<h;y++) for(int x=0;x<w;x++){ int dist=Math.Min(x,w-1-x); double t= dist>=B?0:(Math.PI/2)*(1.0-(double)dist/B);
      dx[y*w+x]=Math.Cos(t)*d[y*w+x]+Math.Sin(t)*d[y*w+(x+w/2)%w]; }
    var dd = new double[w*h];
    for(int y=0;y<h;y++) for(int x=0;x<w;x++){ int dist=Math.Min(y,h-1-y); double t= dist>=B?0:(Math.PI/2)*(1.0-(double)dist/B);
      dd[y*w+x]=Math.Cos(t)*dx[y*w+x]+Math.Sin(t)*dx[((y+h/2)%h)*w+x]; }
    double seamX2=0, seamY2=0;
    for(int y=0;y<h;y++) seamX2+=Math.Abs(dd[y*w]-dd[y*w+w-1]);
    for(int x=0;x<w;x++) seamY2+=Math.Abs(dd[x]-dd[(h-1)*w+x]);
    var o = new byte[w*h*4]; double omean=0;
    for(int k=0;k<w*h;k++){ double v=dd[k]+mean; if(v<0)v=0; if(v>255)v=255; omean+=v;
      o[k*4]=255; o[k*4+1]=255; o[k*4+2]=255; o[k*4+3]=(byte)Math.Round(v); }
    var ob = new Bitmap(w,h,PixelFormat.Format32bppArgb);
    var obd = ob.LockBits(new Rectangle(0,0,w,h), ImageLockMode.WriteOnly, PixelFormat.Format32bppArgb);
    for(int y=0;y<h;y++) Marshal.Copy(o, y*w*4, obd.Scan0 + y*obd.Stride, w*4);
    ob.UnlockBits(obd); ob.Save(outp, ImageFormat.Png); ob.Dispose();
    return String.Format("size {0}x{1}  mean alpha {2:F1} -> {3:F1}  blotch range (low-pass) {4:F1}..{5:F1}  seamX {6:F1} vs interior {7:F1}  seamY {8:F1} vs interior {9:F1}  | after: seamX {10:F1} seamY {11:F1}",
      w,h,mean,omean/(w*h),lmin,lmax,seamX/h,inX/h,seamY/w,inY/w,seamX2/h,seamY2/w);
  }
}
"@
[Grain]::Run($In, $Out, $Radius)
