import SwiftUI

/// Gerçek telefon tuş takımı: numara yaz, sil, ara.
struct DialPadView: View {
    @EnvironmentObject private var store: BridgeStore
    @Environment(\.dismiss) private var dismiss
    @State private var number = ""

    private let rows: [[String]] = [
        ["1", "2", "3"],
        ["4", "5", "6"],
        ["7", "8", "9"],
        ["*", "0", "#"]
    ]

    private let letters: [String: String] = [
        "2": "ABC", "3": "DEF", "4": "GHI", "5": "JKL",
        "6": "MNO", "7": "PQRS", "8": "TUV", "9": "WXYZ", "0": "+"
    ]

    var body: some View {
        ZStack {
            PbBackground().ignoresSafeArea()
            VStack(spacing: 12) {
                HStack {
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .foregroundStyle(Pb.dim)
                            .padding(10)
                            .background(Pb.surface2)
                            .clipShape(Circle())
                    }
                }

                Text(number.isEmpty ? "Numara gir" : number)
                    .font(.system(size: 30, weight: .regular, design: .monospaced))
                    .foregroundStyle(number.isEmpty ? Pb.faint : Pb.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)

                VStack(spacing: 10) {
                    ForEach(rows, id: \.self) { row in
                        HStack(spacing: 16) {
                            ForEach(row, id: \.self) { digit in
                                keyButton(digit)
                            }
                        }
                    }
                }

                HStack(spacing: 26) {
                    Button {
                        if !number.isEmpty { number.removeLast() }
                    } label: {
                        Image(systemName: "delete.left.fill")
                            .font(.system(size: 18))
                            .foregroundStyle(number.isEmpty ? Pb.faint : Pb.dim)
                            .frame(width: 54, height: 54)
                            .background(Pb.surface2)
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .disabled(number.isEmpty)

                    Button {
                        store.placeCall(number)
                        dismiss()
                    } label: {
                        Image(systemName: "phone.fill")
                            .font(.system(size: 24))
                            .foregroundStyle(number.isEmpty ? Pb.faint : .black)
                            .frame(width: 74, height: 74)
                            .background(number.isEmpty ? Pb.surface2 : Pb.mint)
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .disabled(number.isEmpty)

                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 18))
                            .foregroundStyle(Pb.dim)
                            .frame(width: 54, height: 54)
                            .background(Pb.surface2)
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.top, 4)

                Text("Arama pasif telefondan yapılır.")
                    .font(.caption2).foregroundStyle(Pb.faint)
                Spacer(minLength: 6)
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
        }
    }

    @ViewBuilder
    private func keyButton(_ digit: String) -> some View {
        Button {
            number += digit
        } label: {
            VStack(spacing: 2) {
                Text(digit).font(.title2).foregroundStyle(Pb.text)
                if let hint = letters[digit] {
                    Text(hint)
                        .font(.system(size: 9))
                        .tracking(1)
                        .foregroundStyle(Pb.faint)
                }
            }
            .frame(width: 74, height: 66)
            .background(Pb.surface2)
            .clipShape(Circle())
        }
        .buttonStyle(.plain)
    }
}
