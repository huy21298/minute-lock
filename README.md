# MinuteLock

Lớp phủ cho màn hình khóa macOS: 1.440 chấm, mỗi chấm là một phút trong ngày.

## Cài để dùng hằng ngày

```bash
bash ~/side-projects/MinuteLock/install.sh
```

App được cài vào Applications và chạy không cần Xcode. Muốn tự chạy khi bật máy thì bật
**Tự mở khi bật máy** trong cửa sổ cài đặt. Sửa code xong thì chạy lại lệnh trên.

Chỉ một bản chạy cùng lúc: bấm Run trong Xcode thì bản đã cài tự đóng, và ngược lại.

## Chạy thử

1. Mở `MinuteLock.xcodeproj`, chọn đích **My Mac**, bấm **⌘R**.
2. Bấm icon lưới chấm trên menu bar, chọn **Xem thử 5 giây**.
3. Khóa máy bằng **⌃⌘Q**. Mở khóa bằng Touch ID hoặc mật khẩu như thường.

Tắt đồng hồ của macOS để không đè lên lưới:
System Settings › Wallpaper › Clock Appearance › Show large clock › **Never**.

## Nếu có trục trặc

- Lớp phủ chỉ để nhìn, không nhận chuột hay bàn phím. Nếu nó che mất ô mật khẩu,
  cứ dùng Touch ID hoặc gõ mật khẩu rồi Enter.
- Menu của app ghi lại lần khóa gần nhất kèm mã của SkyLight. Mã `0` là thành công.
- Muốn dừng hẳn: chọn **Thoát MinuteLock** trên menu bar, hoặc bấm Stop trong Xcode.

## Cấu trúc

| File | Việc |
|---|---|
| `LockScreenSpace.swift` | Gọi SkyLight (private API) để đưa cửa sổ lên trên màn hình khóa |
| `OverlayController.swift` | Theo dõi khóa và mở khóa, tạo cửa sổ cho từng màn hình |
| `DesktopController.swift` | Cửa sổ nằm trên hình nền, dưới mọi cửa sổ khác |
| `BoardView.swift` | Bảng desktop: vị trí các khung kính, ảnh, thư mục |
| `AlmanacPanel.swift` | Khung lịch vạn niên, lùi, tới hoặc chọn ngày để tra |
| `Almanac.swift` | Tính can chi, hoàng đạo, trực, tiết khí của một ngày |
| `MoonPanel.swift` | Mặt trăng bằng chấm, hàng trăng trong tháng âm, đường đi của mặt trời |
| `Sky.swift` | Tính pha trăng và giờ mặt trời mọc, lặn, không cần mạng |
| `GlassRenderer.swift` | Vẽ sẵn mặt kính kiểu Liquid Glass của bảng desktop thành ảnh tĩnh, chỉ vẽ lại khi đổi hình nền hoặc màn hình |
| `BoardWidgets.swift` | Ngày, lời nhắc, lịch tháng, thời tiết |
| `BoardTimeline.swift` | Lịch hôm nay và ngày mai theo giờ |
| `BoardStore.swift` | Lưu ảnh và thư mục bạn đặt lên bảng |
| `ReminderStore.swift` | Đọc việc từ Reminders, ghi khi bấm đánh dấu xong |
| `Localization.swift` | Tiếng Anh (mặc định), Việt, Trung, dùng `tr("English", "Tiếng Việt", "中文")` |
| `LockScreenView.swift` | Giao diện SwiftUI |
| `AgendaPanel.swift` | Góc dưới bên trái: lịch, hoặc đếm ngược và lưới ngày trong năm |
| `CalendarStore.swift` | Đọc sự kiện 7 ngày tới từ app Lịch (chỉ đọc) |
| `YearProgress.swift` | Ngày thứ mấy trong năm, ngày lễ sắp tới |
| `DisplayState.swift` | Biết màn hình sáng hay tắt, để tắt thì ngừng đọc số liệu và ngừng chuyển động |
| `SettingsWindow.swift` | Cửa sổ cài đặt, hiện mỗi khi mở app |
| `Installer.swift` | Tự chép app vào Applications, đóng bản khác đang chạy |
| `LoginItem.swift` | Tự mở app khi đăng nhập vào máy |
| `LunarDate.swift` | Ngày âm lịch Việt Nam (thuật toán Hồ Ngọc Đức, UTC+7) |
| `MeterPanel.swift` | Bốn dòng pin, CPU, bộ nhớ, mạng (tốc độ tải về) |
| `SystemStats.swift` | Đo số liệu, chỉ chạy khi lớp phủ đang hiện |
| `WeatherStore.swift` | Lấy thời tiết 30 phút một lần, chọn thành phố trong cài đặt |
| `Images/Wallpaper-*.jpg` | Bốn hình nền gốc, vẽ riêng cho app |
| `WallpaperPicker.swift` | Cửa sổ chọn hình nền, tải ảnh, xem trước |
| `WallpaperRenderer.swift` | Vẽ sẵn nền lockscreen thành ảnh tĩnh, đo độ sáng của ảnh |
| `WallpaperStore.swift` | Hình đang dùng, đặt cho mọi màn hình, trả lại hình cũ khi tắt |
| `Theme.swift` | Màu, font, hàm vẽ chấm |
| `MinuteField.swift` | Tính chấm nào là phút đã qua, chưa tới, hay thuộc chữ số |

## Ghi công

- Cách dùng SkyLight tham khảo từ [SkyLightWindow](https://github.com/Lakr233/SkyLightWindow) (MIT).
- Thời tiết: [Open-Meteo](https://open-meteo.com), bản miễn phí cho mục đích phi thương mại.
- Font [Saira](https://fonts.google.com/specimen/Saira), giấy phép OFL trong `Fonts/Saira-OFL.txt`.
