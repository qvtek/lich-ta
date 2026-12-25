"""Lịch âm Việt Nam (UTC+7), thuật toán Hồ Ngọc Đức. Bản mẫu để đối chiếu khi viết Dart và TypeScript.

solar_to_lunar(date) -> (ngày, tháng, năm, nhuận 0/1)
Chạy trực tiếp để sinh lại shared/lunar-test-vectors.json
"""
from math import sin,pi,floor
from datetime import date, timedelta
def jd(d): return d.toordinal()+1721425
def nm(k):
    T=k/1236.85;r=pi/180
    J=2415020.75933+29.53058868*k+0.0001178*T*T-0.000000155*T**3+0.00033*sin((166.56+132.87*T-0.009173*T*T)*r)
    M=359.2242+29.10535608*k-0.0000333*T*T-0.00000347*T**3
    P=306.0253+385.81691806*k+0.0107306*T*T+0.00001236*T**3
    F=21.2964+390.67050646*k-0.0016528*T*T-0.00000239*T**3
    C=(0.1734-0.000393*T)*sin(M*r)+0.0021*sin(2*r*M)-0.4068*sin(P*r)+0.0161*sin(2*r*P)-0.0004*sin(3*r*P)+0.0104*sin(2*r*F)-0.0051*sin(r*(M+P))-0.0074*sin(r*(M-P))+0.0004*sin(r*(2*F+M))-0.0004*sin(r*(2*F-M))-0.0006*sin(r*(2*F+P))+0.0010*sin(r*(2*F-P))+0.0005*sin(r*(2*P+M))
    dt=0.001+0.000839*T+0.0002261*T*T-0.00000845*T**3-0.000000081*T*T*T*T if T<-11 else -0.000278+0.000265*T+0.000262*T*T
    return J+C-dt
def nmd(k,tz): return floor(nm(k)+0.5+tz/24)
def sl(j,tz):
    T=(j-2451545.5-tz/24)/36525;r=pi/180
    M=357.52910+35999.05030*T-0.0001559*T*T-0.00000048*T**3
    L=280.46645+36000.76983*T+0.0003032*T*T
    D=(1.914600-0.004817*T-0.000014*T*T)*sin(r*M)+(0.019993-0.000101*T)*sin(2*r*M)+0.000290*sin(3*r*M)
    L=(L+D)*r; L-=pi*2*floor(L/(pi*2)); return floor(L/pi*6)
def m11(y,tz):
    k=floor((jd(date(y,12,31))-2415021)/29.530588853); n=nmd(k,tz)
    return nmd(k-1,tz) if sl(n,tz)>=9 else n
def leap(a,tz):
    k=floor((a-2415021.076998695)/29.530588853+0.5);i=1;arc=sl(nmd(k+1,tz),tz)
    while True:
        last=arc;i+=1;arc=sl(nmd(k+i,tz),tz)
        if arc==last or i>=14: break
    return i-1
def solar_to_lunar(d,tz=7):
    n=jd(d);k=floor((n-2415021.076998695)/29.530588853)+1;ms=nmd(k,tz)
    # Lùi một tháng có khi chưa đủ (07/05/2054, 09/04/2062), nên phải lặp
    while ms>n: k-=1;ms=nmd(k,tz)
    a=m11(d.year,tz);b=a
    if a>=ms: y=d.year;a=m11(d.year-1,tz)
    else: y=d.year+1;b=m11(d.year+1,tz)
    diff=(ms-a)//29;lp=0;m=diff+11
    if b-a>365:
        q=leap(a,tz)
        if diff>=q:
            m=diff+10
            if diff==q: lp=1
    if m>12:m-=12
    if m>=11 and diff<4:y-=1
    return n-ms+1,m,y,lp


def month_starts(first=1900, last=2100):
    d = date(first, 1, 1)
    out = []
    while d <= date(last, 12, 31):
        day, m, y, lp = solar_to_lunar(d)
        if day == 1:
            out.append([d.isoformat(), m, y, lp])
            d += timedelta(28)
        d += timedelta(1)
    return out


if __name__ == "__main__":
    import json, os
    path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "shared", "lunar-test-vectors.json")
    rows = month_starts()
    head = {"timezone": "UTC+7", "columns": ["solar_date", "lunar_month", "lunar_year", "is_leap"],
            "note": "Mỗi dòng là ngày mùng 1 của một tháng âm"}
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write(json.dumps(head, ensure_ascii=False)[:-1] + ', "month_starts": [\n')
        f.write(",\n".join(json.dumps(r) for r in rows) + "\n]}\n")
    print(len(rows), "tháng")
