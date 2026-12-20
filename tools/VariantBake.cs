using System;
using System.Drawing;
using System.Drawing.Imaging;

// The index is the atlas cell. Void reuses the fractures with a different spectrum.
public static class VariantBake {
    static double Sat(double t) { return Math.Min(1,Math.Max(0,t)); }
    static int Byte(double v) { return (int)Math.Round(Sat(v/255)*255); }
    static int Mirror(double t) { return 6+(int)(405*Math.Abs(t-2*Math.Floor((t+1)/2))); }

    static Color Shade(Color c, Color m, int id, double x, double y, double z) {
        double r=c.R,g=c.G,b=c.B;
        double value=Math.Max(r,Math.Max(g,b));
        double mask=Sat((value-30)/40)*Sat((255-Math.Min(r,Math.Min(g,b)))/46);
        if (r>1.35*g && b>g*.76 && r>165 && b>85) return c;
        double weight=.62, light=.48+value/380;
        double red=m.R,green=m.G,blue=m.B;
        switch(id) {
            case 0: mask*=Sat((b-r)/52); weight=.52; break;
            case 1: mask*=Sat((r-b)/42); weight=.58; break;
            case 2: mask*=Sat((b-g-15)/52); weight=.76; break;
            case 3: mask*=Sat((b-g-52)/46)*Sat((y+.035)*14); weight=.76; break;
            case 4: mask*=Sat((155-r)/58); weight=.83; light=.98; break;
            case 5: mask*=Sat((48-Math.Abs(r-b))/30); weight=.74; break;
            case 6: mask*=Sat((190-r)/80); weight=.87; light=1.04; break;
            case 7: mask*=Sat((g-r+12)/50)*Sat((y+.6)*1.5); weight=.74; break;
            case 8:
                double sun=Sat((value-172)/70);
                r=32+240*sun; g=38+189*sun; b=105+19*sun;
                weight=.88-.74*sun; light=1.1; break;
            case 9:
                red=m.R*.66; green=m.G*.36; blue=m.R*.92+m.G*.4;
                weight=.72; light=1.05; break;
        }
        if(id==6 || id==7) {
            double face=Math.Pow(x/.26,2)+Math.Pow((y-.235)/.16,2);
            mask*=1-Sat((1.6-face)*1.7)*Sat((z-.1)*9);
        }
        if(id>=8) {
            double face=Math.Pow((y-.20)/.205,2)+Math.Pow((z-.475)/.31,2);
            mask*=1-Sat((1.4-face)*1.6)*(id==8 ? .62 : 1);
        }
        double k=weight*mask;
        if(id==8) {
            r=c.R+(r-c.R)*mask; g=c.G+(g-c.G)*mask; b=c.B+(b-c.B)*mask;
        }
        return Color.FromArgb(c.A,Byte(r*(1-k)+red*light*k),Byte(g*(1-k)+green*light*k),Byte(b*(1-k)+blue*light*k));
    }

    // Orthographic proof on the rig's bind mesh. No Roblox asset upload required.
    static void Proof(Bitmap map,string folder,string name,int id,byte[] buf,int count,int[] offsets) {
        int n=320;
        using(var frame=new Bitmap(n,n)) {
            double[] depth=new double[n*n];
            double[,] v=new double[3,5];
            for(int i=0;i<count;i+=3) {
                for(int j=0;j<3;j++) {
                    int index=BitConverter.ToInt32(buf,offsets[0]+4*(i+j));
                    for(int k=0;k<2;k++) v[j,3+k]=map.Width*BitConverter.ToSingle(buf,offsets[2]+8*index+4*k);
                    double x=BitConverter.ToSingle(buf,offsets[1]+12*index);
                    double y=BitConverter.ToSingle(buf,offsets[1]+12*index+4);
                    double z=BitConverter.ToSingle(buf,offsets[1]+12*index+8);
                    double theta=Math.PI + (id>=8 ? .44 : .18);
                    double d=-Math.Cos(theta)*z+Math.Sin(theta)*x;
                    v[j,0]=160-148*(Math.Cos(theta)*x+Math.Sin(theta)*z);
                    v[j,1]=160-148*(.985*y-.17*d);
                    v[j,2]=148*(3+.17*y+.985*d);
                }
                double u=v[0,0],w=v[0,1],a=v[1,0]-u,b=v[1,1]-w,c=v[2,0]-u,dv=v[2,1]-w;
                double det=a*dv-b*c;
                if(Math.Abs(det)<1e-7) continue;
                double dz=v[1,2]-v[0,2],ez=v[2,2]-v[0,2];
                double nx=(b*ez-dz*dv)/det,ny=(dz*c-a*ez)/det;
                double lighting=.68+.45*Sat((.65-.38*nx-.64*ny)/Math.Sqrt(1+nx*nx+ny*ny));
                int x0=Math.Max(0,(int)(u+Math.Min(0,Math.Min(a,c))));
                int y0=Math.Max(0,(int)(w+Math.Min(0,Math.Min(b,dv))));
                double x1=Math.Min(n-1,u+Math.Max(0,Math.Max(a,c)));
                double y1=Math.Min(n-1,w+Math.Max(0,Math.Max(b,dv)));
                for(int y=y0;y<=y1;y++) for(int x=x0;x<=x1;x++) {
                    double f=((x-u)*dv-(y-w)*c)/det,g=((y-w)*a-(x-u)*b)/det;
                    double z=v[0,2]+f*dz+g*ez;
                    if(f<0 || g<0 || f+g>1 || z<=depth[y*n+x]) continue;
                    depth[y*n+x]=z;
                    Color m=map.GetPixel((int)(v[0,3]*(1-f-g)+v[1,3]*f+v[2,3]*g),
                        (int)(v[0,4]*(1-f-g)+v[1,4]*f+v[2,4]*g));
                    frame.SetPixel(x,y,Color.FromArgb(Byte(m.R*lighting),Byte(m.G*lighting),Byte(m.B*lighting)));
                }
            }
            using(var g=Graphics.FromImage(sheet)) {
                int x=id/2*n,y=id%2*(n+40);
                using(var bg=new SolidBrush(Color.FromArgb(36,45,71))) g.FillRectangle(bg,x,y,n,n+40);
                g.DrawImageUnscaled(frame,x,y);
                using(var font=new Font("Segoe UI",13,FontStyle.Bold))
                    g.DrawString(name.Replace("_","  /  "),font,Brushes.White,x+50,y+n);
            }
            if(id==9) sheet.Save(folder+"/_lineup.png",ImageFormat.Png);
        }
    }
    static Bitmap sheet=new Bitmap(1600,720);
    public static void Bake(string folder,string name,int id,byte[] buf,int count,int[] offsets) {
        using(var atlas=new Bitmap(folder+"/_materials.png"))
        using(var map=new Bitmap(folder+"/"+name+".png")) {
            int n=map.Width, tile=id==9?6:id;
            int[] covered=new int[n*n];
            double[,] v=new double[3,5];
            for(int i=0;i<count;i+=3) {
                for(int j=0;j<3;j++) {
                    int index=BitConverter.ToInt32(buf,offsets[0]+4*(i+j));
                    for(int k=0;k<2;k++) v[j,k]=n*BitConverter.ToSingle(buf,offsets[2]+8*index+4*k)-.5;
                    for(int k=0;k<3;k++) v[j,k+2]=BitConverter.ToSingle(buf,offsets[1]+12*index+4*k);
                }
                double u=v[0,0],w=v[0,1],a=v[1,0]-u,b=v[1,1]-w,c=v[2,0]-u,d=v[2,1]-w;
                double det=a*d-b*c;
                if(Math.Abs(det)<1e-7) continue;
                int x0=Math.Max(0,(int)(u+Math.Min(0,Math.Min(a,c))));
                int y0=Math.Max(0,(int)(w+Math.Min(0,Math.Min(b,d))));
                double x1=Math.Min(n-1,u+Math.Max(0,Math.Max(a,c)));
                double y1=Math.Min(n-1,w+Math.Max(0,Math.Max(b,d)));
                for(int y=y0;y<=y1;y++) for(int x=x0;x<=x1;x++) {
                    double f=((x-u)*d-(y-w)*c)/det,g=((y-w)*a-(x-u)*b)/det;
                    if(f<0 || g<0 || f+g>1 || covered[y*n+x]!=0) continue;
                    double X=v[0,2]*(1-f-g)+v[1,2]*f+v[2,2]*g;
                    double Y=v[0,3]*(1-f-g)+v[1,3]*f+v[2,3]*g;
                    double Z=v[0,4]*(1-f-g)+v[1,4]*f+v[2,4]*g;
                    double scale=id==2 || id==8 ? .52 : .82;
                    int tx=tile%3*418+Mirror(.54+scale*(X+.54*Z));
                    int ty=tile/3*418+Mirror(.48+scale*(-Y+.21*Z));
                    map.SetPixel(x,y,Shade(map.GetPixel(x,y),atlas.GetPixel(tx,ty),id,X,Y,Z));
                    covered[y*n+x]=1;
                }
            }
            // UV gutters for mipmaps.
            int[] delta={-1,1,-n,n};
            for(int pass=1;pass<=4;pass++) for(int i=n;i<n*n-n;i++) {
                if(covered[i]!=0) continue;
                foreach(int off in delta) {
                    int j=i+off;
                    if(covered[j]!=pass || Math.Abs(i%n-j%n)>1) continue;
                    map.SetPixel(i%n,i/n,map.GetPixel(j%n,j/n));
                    covered[i]=pass+1;
                    break;
                }
            }
            map.Save(folder+"/baked/"+name+".png",ImageFormat.Png);
            Proof(map,folder,name,id,buf,count,offsets);
        }
    }
}

