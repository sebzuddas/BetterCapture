//
//  DeskCameraPhotoStatus.swift
//  BetterCapture
//

import Foundation

/// What became of the last photo of the mat
nonisolated enum DeskCameraPhotoStatus: Equatable, Sendable {
    case none
    case taking
    case saved(URL, measuredWith: DeskCameraPhotoRecord.Reference)
    case failed(DeskCameraPhotoError)
}
