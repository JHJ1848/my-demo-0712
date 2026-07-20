#!/usr/bin/env python3
"""Deterministically split generated asset sheets into transparent item PNGs."""

from __future__ import annotations

import argparse
import hashlib
import json
import platform
import shutil
from dataclasses import dataclass
from pathlib import Path

import numpy as np
import scipy
from PIL import Image, __version__ as PILLOW_VERSION
from scipy import ndimage


PROJECT_ROOT = Path(__file__).resolve().parents[1]
ASSETS_ROOT = PROJECT_ROOT / "assets"
OUTPUT_ROOT = ASSETS_ROOT / "processed"
SCRIPT_PATH = Path(__file__).resolve()
ALGORITHM_VERSION = "split-image-library/2.3.0"
CANONICAL_COMMAND = "python tools/split_image_library.py --verify"

SHEETS = {
    "building/building.png": ("main", "building", 12),
    "building/building-mine.png": ("mine", "building", 12),
    "building/building-port.png": ("port", "building", 12),
    "decoration/decoration.png": ("main", "decoration", 17),
    "decoration/decoration-mine.png": ("mine", "decoration", 20),
    "decoration/decoration-port.png": ("port", "decoration", 17),
    "road/road.png": ("main", "road", 32),
    "road/road-mine.png": ("mine", "road", 25),
    "road/road-port.png": ("port", "road", 32),
    "role/role.png": ("main", "role", 16),
    "role/role-mine.png": ("mine", "role", 16),
    "role/role-port.png": ("port", "role", 16),
}

BACKGROUNDS = {
    "main_scenario/ChatGPT Image 2026年7月14日 22_12_22.png": "main",
    "mine_scenario/base_map.png": "mine",
    "port_scenario/base_map.png": "port",
}

METHOD_BASE = {
    "name": "robust-background-plane+rgb-distance+connected-components+despill",
    "background_model": "per-channel quadratic plane, iteratively fitted to bright low-chroma samples",
    "rgb_distance_core_threshold": 25,
    "rgb_distance_alpha_low": 4,
    "rgb_distance_alpha_high": 18,
    "opening_kernel": [2, 2],
    "minimum_component_area": 500,
    "minimum_component_extent": 24,
    "component_influence_dilation": 8,
    "source_bbox_margin": 12,
    "alpha_visibility_threshold": 1,
    "despill_model": "inverse alpha composite against fitted background plane",
    "despill_strength": 1.0,
    "despill_alpha_floor": 0.15,
    "edge_contract_pixels": 1,
    "soft_matte_sigma": 0.45,
    "exterior_cleanup_band_pixels": 4,
    "exterior_distance_alpha_low": 8,
    "exterior_distance_alpha_high": 20,
    "alpha_cleanup_floor": 8,
    "white_outline_removal": {
        "enabled": True,
        "iterations": 4,
        "minimum_channel": 195,
        "maximum_chroma": 55,
        "maximum_background_distance": 40,
        "maximum_thickness": 4,
        "broad_region_contract_iterations": 2,
        "minimum_inner_contrast": 12,
        "soft_matte_pixels": 1,
        "exposed_edge_alpha_max": 192,
    },
    "exterior_pale_speckle_removal": {
        "enabled": True,
        "scenarios": ["main"],
        "maximum_background_distance": 72,
    },
    "exterior_edge_feather": {
        "enabled": True,
        "scenarios": ["main"],
        "categories": ["building", "decoration"],
        "alpha_max": 160,
    },
}


@dataclass(frozen=True)
class Component:
    label: int
    area: int
    box: tuple[int, int, int, int]

    @property
    def center(self) -> tuple[float, float]:
        left, top, right, bottom = self.box
        return ((left + right) / 2.0, (top + bottom) / 2.0)

    @property
    def height(self) -> int:
        return self.box[3] - self.box[1]


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def safe_clean_output() -> None:
    resolved_project = PROJECT_ROOT.resolve()
    resolved_output = OUTPUT_ROOT.resolve()
    if resolved_output != resolved_project / "assets" / "processed":
        raise RuntimeError(f"Refusing unexpected output path: {resolved_output}")
    if resolved_project not in resolved_output.parents:
        raise RuntimeError(f"Output is outside project: {resolved_output}")
    resolved_output.mkdir(parents=True, exist_ok=True)
    for child in resolved_output.iterdir():
        if child.is_dir():
            shutil.rmtree(child)
        else:
            child.unlink()


def design_matrix(height: int, width: int, step: int = 8) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    ys, xs = np.mgrid[0:height:step, 0:width:step]
    nx = xs.astype(np.float64) / max(width - 1, 1)
    ny = ys.astype(np.float64) / max(height - 1, 1)
    matrix = np.column_stack(
        [np.ones(nx.size), nx.ravel(), ny.ravel(), (nx * nx).ravel(), (ny * ny).ravel(), (nx * ny).ravel()]
    )
    return matrix, ys.ravel(), xs.ravel()


def fit_background_plane(rgb: np.ndarray) -> tuple[np.ndarray, dict]:
    height, width, _ = rgb.shape
    matrix, ys, xs = design_matrix(height, width)
    samples = rgb[ys, xs].astype(np.float64)
    bright_low_chroma = (samples.min(axis=1) >= 210) & (np.ptp(samples, axis=1) <= 35)
    selected = bright_low_chroma.copy()

    # Robust iterations discard bright object pixels that do not follow the sheet background gradient.
    coefficients = np.zeros((6, 3), dtype=np.float64)
    for _ in range(4):
        coefficients, *_ = np.linalg.lstsq(matrix[selected], samples[selected], rcond=None)
        residual = np.linalg.norm(samples - matrix @ coefficients, axis=1)
        selected = bright_low_chroma & (residual <= 12.0)

    full_y, full_x = np.mgrid[0:height, 0:width]
    nx = full_x.astype(np.float64) / max(width - 1, 1)
    ny = full_y.astype(np.float64) / max(height - 1, 1)
    full_matrix = np.stack([np.ones_like(nx), nx, ny, nx * nx, ny * ny, nx * ny], axis=-1)
    predicted = np.clip(full_matrix @ coefficients, 0, 255)
    evidence = {
        "fit_sample_count": int(selected.sum()),
        "fit_sample_step": 8,
        "fit_residual_limit": 12,
        "coefficients": [[round(float(value), 8) for value in row] for row in coefficients],
    }
    return predicted, evidence


def detect_components(
    rgb: np.ndarray,
    predicted_background: np.ndarray,
    method: dict,
) -> tuple[np.ndarray, list[Component]]:
    distance = np.linalg.norm(rgb.astype(np.float64) - predicted_background, axis=2)
    core = distance >= method["rgb_distance_core_threshold"]
    core = ndimage.binary_opening(core, structure=np.ones(method["opening_kernel"], dtype=bool))
    labels, _ = ndimage.label(core)
    components: list[Component] = []
    for label_id, slices in enumerate(ndimage.find_objects(labels), start=1):
        if slices is None:
            continue
        y_slice, x_slice = slices
        area = int(np.count_nonzero(labels[slices] == label_id))
        width = x_slice.stop - x_slice.start
        height = y_slice.stop - y_slice.start
        if area < method["minimum_component_area"] or min(width, height) < method["minimum_component_extent"]:
            continue
        components.append(
            Component(label_id, area, (x_slice.start, y_slice.start, x_slice.stop, y_slice.stop))
        )
    return labels, reading_order(components)


def reading_order(components: list[Component]) -> list[Component]:
    if not components:
        return []
    threshold = max(50.0, float(np.median([item.height for item in components])) * 0.45)
    rows: list[list[Component]] = []
    for item in sorted(components, key=lambda value: (value.center[1], value.center[0])):
        if not rows or abs(item.center[1] - np.mean([entry.center[1] for entry in rows[-1]])) > threshold:
            rows.append([item])
        else:
            rows[-1].append(item)
    return [item for row in rows for item in sorted(row, key=lambda value: value.center[0])]


def extract_item(
    rgb: np.ndarray,
    predicted_background: np.ndarray,
    labels: np.ndarray,
    component: Component,
    method: dict,
) -> tuple[Image.Image, tuple[int, int, int, int], dict]:
    height, width, _ = rgb.shape
    left, top, right, bottom = component.box
    margin = method["source_bbox_margin"]
    left, top = max(0, left - margin), max(0, top - margin)
    right, bottom = min(width, right + margin), min(height, bottom + margin)
    region = np.s_[top:bottom, left:right]

    distance = np.linalg.norm(rgb[region].astype(np.float64) - predicted_background[region], axis=2)
    normalized = np.clip(
        (distance - method["rgb_distance_alpha_low"])
        / (method["rgb_distance_alpha_high"] - method["rgb_distance_alpha_low"]),
        0.0,
        1.0,
    )
    smooth_alpha = normalized * normalized * (3.0 - 2.0 * normalized)

    # Limit the matte to pixels spatially connected with this item, excluding neighboring sheet noise.
    component_core = labels[region] == component.label
    influence = ndimage.binary_dilation(component_core, iterations=method["component_influence_dilation"])
    raw_alpha = smooth_alpha * influence
    raw_alpha_u8 = np.rint(raw_alpha * 255.0).astype(np.uint8)

    # Only the zero-alpha area connected to the crop boundary is background. Its inward distance
    # creates an exterior contour band without touching internal holes or pale details.
    zero_alpha = raw_alpha_u8 == 0
    exterior_seed = np.zeros_like(zero_alpha)
    exterior_seed[[0, -1], :] = zero_alpha[[0, -1], :]
    exterior_seed[:, [0, -1]] |= zero_alpha[:, [0, -1]]
    exterior_background = ndimage.binary_propagation(
        exterior_seed,
        structure=np.ones((3, 3), dtype=bool),
        mask=zero_alpha,
    )
    exterior_depth = ndimage.distance_transform_edt(~exterior_background)
    exterior_band = (raw_alpha_u8 > 0) & (exterior_depth <= method["exterior_cleanup_band_pixels"])

    distance_matte = np.clip(
        (distance - method["exterior_distance_alpha_low"])
        / (method["exterior_distance_alpha_high"] - method["exterior_distance_alpha_low"]),
        0.0,
        1.0,
    )
    distance_matte = distance_matte * distance_matte * (3.0 - 2.0 * distance_matte)
    if method["soft_matte_sigma"] > 0:
        distance_matte = ndimage.gaussian_filter(
            distance_matte,
            sigma=method["soft_matte_sigma"],
            mode="constant",
            cval=0.0,
        )
    contract = method["edge_contract_pixels"]
    if contract > 0:
        distance_matte = ndimage.grey_erosion(
            distance_matte,
            size=(contract * 2 + 1, contract * 2 + 1),
            mode="constant",
            cval=0.0,
        )
    refined_alpha = raw_alpha.copy()
    mutable_matte = exterior_band & (distance < method["exterior_distance_alpha_high"]) & (raw_alpha_u8 < 255)
    refined_alpha[mutable_matte] = np.minimum(raw_alpha[mutable_matte], distance_matte[mutable_matte])
    alpha = np.rint(refined_alpha * 255.0).astype(np.uint8)
    alpha[exterior_band & (alpha <= method["alpha_cleanup_floor"])] = 0

    # Inverse-composite only the surviving soft exterior matte against the fitted background
    # surface. Internal RGB, including intentional white artwork, remains byte-for-byte unchanged.
    observed = rgb[region].astype(np.float64)
    background = predicted_background[region]
    despilled_rgb = rgb[region].copy()
    despill_mask = exterior_band & (alpha > method["alpha_cleanup_floor"]) & (alpha < 245)
    if np.any(despill_mask):
        matte = np.maximum(alpha.astype(np.float64) / 255.0, method["despill_alpha_floor"])[..., None]
        recovered = (observed - (1.0 - matte) * background) / matte
        recovered = np.clip(
            observed * (1.0 - method["despill_strength"]) + recovered * method["despill_strength"],
            0,
            255,
        )
        # Low-alpha inverse compositing is numerically unstable. Propagate the nearest trusted
        # foreground colour there, and transition to the recovered colour as matte confidence rises.
        trusted_foreground = component_core | (raw_alpha_u8 >= 245)
        _, nearest_indices = ndimage.distance_transform_edt(
            ~trusted_foreground,
            return_indices=True,
        )
        propagated = observed[nearest_indices[0], nearest_indices[1]]
        recovery_confidence = np.clip((matte - 0.35) / 0.4, 0.0, 1.0)
        stable_recovered = propagated * (1.0 - recovery_confidence) + recovered * recovery_confidence
        despilled_rgb[despill_mask] = np.rint(stable_recovered[despill_mask]).astype(np.uint8)

    # Remove only thin, bright low-chroma strokes reached from the exterior transparent region.
    # A nearby darker/coloured support pixel is required, so broad white clothes and internal
    # details are not treated as an outline.
    outline_method = method["white_outline_removal"]
    outline_rgb = despilled_rgb
    outline_brightness = outline_rgb.astype(np.float64).mean(axis=2)
    outline_like = (
        (outline_rgb.min(axis=2) >= outline_method["minimum_channel"])
        & (np.ptp(outline_rgb, axis=2) <= outline_method["maximum_chroma"])
        & (distance <= outline_method["maximum_background_distance"])
    )
    coloured_support = (alpha > method["alpha_cleanup_floor"]) & ~outline_like
    support_distance, support_indices = ndimage.distance_transform_edt(
        ~coloured_support,
        return_indices=True,
    )
    support_brightness = outline_brightness[support_indices[0], support_indices[1]]
    pre_outline_visible = alpha > method["alpha_cleanup_floor"]
    pre_outline_zero = ~pre_outline_visible
    pre_outline_seed = np.zeros_like(pre_outline_zero)
    pre_outline_seed[[0, -1], :] = pre_outline_zero[[0, -1], :]
    pre_outline_seed[:, [0, -1]] |= pre_outline_zero[:, [0, -1]]
    pre_outline_exterior = ndimage.binary_propagation(
        pre_outline_seed,
        structure=np.ones((3, 3), dtype=bool),
        mask=pre_outline_zero,
    )
    pre_outline_depth = ndimage.distance_transform_edt(~pre_outline_exterior)
    outline_labels, _ = ndimage.label(outline_like & pre_outline_visible, structure=np.ones((3, 3), dtype=bool))
    removable_outline = np.zeros_like(outline_like)
    broad_outline = np.zeros_like(outline_like)
    for outline_label, slices in enumerate(ndimage.find_objects(outline_labels), start=1):
        if slices is None:
            continue
        component_mask = outline_labels[slices] == outline_label
        if not np.any(component_mask & (pre_outline_depth[slices] <= 1.0)):
            continue
        thickness = float(np.max(support_distance[slices][component_mask]))
        contrast = float(np.median((outline_brightness - support_brightness)[slices][component_mask]))
        destination = removable_outline if (
            thickness <= outline_method["maximum_thickness"]
            and contrast >= outline_method["minimum_inner_contrast"]
        ) else broad_outline
        destination[slices] |= component_mask
    outline_alpha_before = alpha.copy()
    removed_outline = np.zeros_like(removable_outline)
    if outline_method["enabled"]:
        total_iterations = max(
            outline_method["iterations"],
            outline_method["broad_region_contract_iterations"],
        )
        for iteration in range(total_iterations):
            outline_visible = alpha > method["alpha_cleanup_floor"]
            outline_zero = ~outline_visible
            outline_seed = np.zeros_like(outline_zero)
            outline_seed[[0, -1], :] = outline_zero[[0, -1], :]
            outline_seed[:, [0, -1]] |= outline_zero[:, [0, -1]]
            outline_exterior = ndimage.binary_propagation(
                outline_seed,
                structure=np.ones((3, 3), dtype=bool),
                mask=outline_zero,
            )
            exterior_boundary = outline_visible & ndimage.binary_dilation(
                outline_exterior,
                structure=np.ones((3, 3), dtype=bool),
            )
            peel = exterior_boundary & (
                (removable_outline if iteration < outline_method["iterations"] else False)
                | (broad_outline if iteration < outline_method["broad_region_contract_iterations"] else False)
            )
            if not np.any(peel):
                break
            alpha[peel] = 0
            removed_outline |= peel

    # Feather the newly exposed edge by one pixel and bleed the nearest coloured support into any
    # surviving pale fringe. This avoids both hard stair-steps and a second white halo.
    softened_outline_edge = (
        (alpha > method["alpha_cleanup_floor"])
        & ndimage.binary_dilation(
            removed_outline,
            iterations=outline_method["soft_matte_pixels"],
        )
    )
    alpha[softened_outline_edge] = np.minimum(
        alpha[softened_outline_edge],
        outline_method["exposed_edge_alpha_max"],
    )
    pale_soft_edge = softened_outline_edge & outline_like
    despilled_rgb[pale_soft_edge] = outline_rgb[
        support_indices[0][pale_soft_edge],
        support_indices[1][pale_soft_edge],
    ]

    # Tiny pale fragments that still touch the transparent exterior are sheet-matte residue,
    # not interior highlights. Limit removal to disconnected speckles so pale stones and art
    # contours with meaningful area remain intact.
    logical_visible = alpha >= method["alpha_visibility_threshold"]
    logical_slices = ndimage.find_objects(logical_visible.astype(np.uint8))
    if not logical_slices:
        raise RuntimeError(f"Empty alpha result for component {component.label}")
    logical_y_slice, logical_x_slice = logical_slices[0]
    exterior_pale_method = method["exterior_pale_speckle_removal"]
    pale_speckle_before = np.zeros_like(outline_like)
    if exterior_pale_method["enabled"]:
        visible_before_speckle = alpha > method["alpha_cleanup_floor"]
        zero_before_speckle = ~visible_before_speckle
        seed_before_speckle = np.zeros_like(zero_before_speckle)
        seed_before_speckle[[0, -1], :] = zero_before_speckle[[0, -1], :]
        seed_before_speckle[:, [0, -1]] |= zero_before_speckle[:, [0, -1]]
        exterior_before_speckle = ndimage.binary_propagation(
            seed_before_speckle,
            structure=np.ones((3, 3), dtype=bool),
            mask=zero_before_speckle,
        )
        pale_speckle = (
            (despilled_rgb.min(axis=2) >= outline_method["minimum_channel"])
            & (np.ptp(despilled_rgb, axis=2) <= outline_method["maximum_chroma"])
            & (distance <= exterior_pale_method["maximum_background_distance"])
        )
        # Treat candidate matte pixels as passable while tracing from the crop boundary. This
        # reaches opaque white islands linked to the exterior through the same fringe, while
        # leaving enclosed highlights and ground stones alone.
        exterior_pale_path = ndimage.binary_propagation(
            exterior_before_speckle,
            structure=np.ones((3, 3), dtype=bool),
            mask=zero_before_speckle | pale_speckle,
        )
        pale_speckle_before = pale_speckle & exterior_pale_path
        alpha[pale_speckle_before] = 0

    visible = alpha >= method["alpha_visibility_threshold"]
    feathered_edge = np.zeros_like(alpha, dtype=bool)
    feather_method = method["exterior_edge_feather"]
    if feather_method["enabled"]:
        feather_visible = alpha > method["alpha_cleanup_floor"]
        feather_zero = ~feather_visible
        feather_seed = np.zeros_like(feather_zero)
        feather_seed[[0, -1], :] = feather_zero[[0, -1], :]
        feather_seed[:, [0, -1]] |= feather_zero[:, [0, -1]]
        feather_exterior = ndimage.binary_propagation(
            feather_seed,
            structure=np.ones((3, 3), dtype=bool),
            mask=feather_zero,
        )
        # Soften only the existing alpha transition next to exterior transparency. Fully opaque
        # pixel-art geometry and all RGB values remain unchanged.
        feathered_edge = (
            feather_visible
            & (alpha < 255)
            & ndimage.binary_dilation(feather_exterior, structure=np.ones((3, 3), dtype=bool))
        )
        alpha[feathered_edge] = np.minimum(alpha[feathered_edge], feather_method["alpha_max"])
        visible = alpha >= method["alpha_visibility_threshold"]
    final_zero_alpha = ~visible
    final_exterior_seed = np.zeros_like(final_zero_alpha)
    final_exterior_seed[[0, -1], :] = final_zero_alpha[[0, -1], :]
    final_exterior_seed[:, [0, -1]] |= final_zero_alpha[:, [0, -1]]
    final_exterior_background = ndimage.binary_propagation(
        final_exterior_seed,
        structure=np.ones((3, 3), dtype=bool),
        mask=final_zero_alpha,
    )
    final_exterior_depth = ndimage.distance_transform_edt(~final_exterior_background)
    raw_edge_ring = (raw_alpha_u8 > method["alpha_cleanup_floor"]) & (exterior_depth <= 1.0)
    final_edge_ring = (alpha > method["alpha_cleanup_floor"]) & (final_exterior_depth <= 1.0)
    raw_near_white = (rgb[region].min(axis=2) >= 220) & (np.ptp(rgb[region], axis=2) <= 35)
    final_near_white = (despilled_rgb.min(axis=2) >= 220) & (np.ptp(despilled_rgb, axis=2) <= 35)
    raw_edge_residue = raw_edge_ring & (distance <= 12) & raw_near_white
    final_edge_residue = final_edge_ring & (distance <= 12) & final_near_white
    before_outline_visible = outline_alpha_before > method["alpha_cleanup_floor"]
    before_outline_pixels = before_outline_visible & (pre_outline_depth <= 4.0) & outline_like
    after_outline_pixels = (alpha > method["alpha_cleanup_floor"]) & (final_exterior_depth <= 4.0) & outline_like
    pale_speckle_after = pale_speckle_before & (alpha > method["alpha_cleanup_floor"])
    visible_slices = ndimage.find_objects(visible.astype(np.uint8))
    if not visible_slices:
        raise RuntimeError(f"Empty alpha result for component {component.label}")
    rgba = np.dstack([despilled_rgb, alpha])[logical_y_slice, logical_x_slice]
    # Transparent RGB is normalized to zero so pixel hashes are stable and free of hidden background residue.
    rgba[rgba[:, :, 3] == 0, :3] = 0
    alpha_y_slice, alpha_x_slice = visible_slices[0]
    crop_box = (
        left + logical_x_slice.start,
        top + logical_y_slice.start,
        left + logical_x_slice.stop,
        top + logical_y_slice.stop,
    )
    evidence = {
        "component_label": component.label,
        "component_area": component.area,
        "core_bbox": list(component.box),
        "alpha_bbox": [
            int(alpha_x_slice.start - logical_x_slice.start),
            int(alpha_y_slice.start - logical_y_slice.start),
            int(alpha_x_slice.stop - logical_x_slice.start),
            int(alpha_y_slice.stop - logical_y_slice.start),
        ],
        "visible_alpha_pixels": int(np.count_nonzero(rgba[:, :, 3])),
        "opaque_alpha_pixels": int(np.count_nonzero(rgba[:, :, 3] == 255)),
        "exterior_cleanup_band_pixels": int(np.count_nonzero(exterior_band)),
        "despilled_pixels": int(np.count_nonzero(despill_mask)),
        "exterior_pale_speckles": {
            "before_pixels": int(np.count_nonzero(pale_speckle_before)),
            "after_pixels": int(np.count_nonzero(pale_speckle_after)),
        },
        "exterior_edge_feathered_pixels": int(np.count_nonzero(feathered_edge)),
        "edge_residue_before": {
            "ring_pixels": int(np.count_nonzero(raw_edge_ring)),
            "near_white_distance_le_12_pixels": int(np.count_nonzero(raw_edge_residue)),
        },
        "edge_residue_after": {
            "ring_pixels": int(np.count_nonzero(final_edge_ring)),
            "near_white_distance_le_12_pixels": int(np.count_nonzero(final_edge_residue)),
        },
        "white_outline_pixels_before": int(np.count_nonzero(before_outline_pixels)),
        "white_outline_pixels_after": int(np.count_nonzero(after_outline_pixels)),
        "white_outline_pixels_removed": int(np.count_nonzero(removed_outline)),
    }
    return Image.fromarray(rgba, mode="RGBA"), crop_box, evidence


def build(method: dict) -> dict:
    safe_clean_output()
    manifest: dict = {
        "schema_version": 2,
        "project": "my-demo-0712",
        "output_root": "assets/processed",
        "audit": {
            "algorithm_version": ALGORITHM_VERSION,
            "python_version": platform.python_version(),
            "pillow_version": PILLOW_VERSION,
            "numpy_version": np.__version__,
            "scipy_version": scipy.__version__,
            "splitter_script_sha256": sha256(SCRIPT_PATH),
            "reproduction_command": CANONICAL_COMMAND,
        },
        "generator": {
            "algorithm_version": ALGORITHM_VERSION,
            "canonical_command": CANONICAL_COMMAND,
            "script": SCRIPT_PATH.relative_to(PROJECT_ROOT).as_posix(),
            "script_sha256": sha256(SCRIPT_PATH),
            "runtime": {
                "python": platform.python_version(),
                "pillow": PILLOW_VERSION,
                "numpy": np.__version__,
                "scipy": scipy.__version__,
            },
        },
        "ordering": "top-to-bottom rows, left-to-right within rows",
        "method": method,
        "sources": [],
        "items": [],
        "backgrounds": [],
    }

    for relative_source, (scenario, category, expected_count) in SHEETS.items():
        source = ASSETS_ROOT / relative_source
        source_hash_before = sha256(source)
        rgb = np.asarray(Image.open(source).convert("RGB"), dtype=np.uint8)
        predicted, fit_evidence = fit_background_plane(rgb)
        labels, components = detect_components(rgb, predicted, method)
        if len(components) != expected_count:
            raise RuntimeError(
                f"{relative_source}: detected {len(components)} items, expected {expected_count}; refusing ambiguous output"
            )
        source_record = {
            "source": f"assets/{relative_source}",
            "source_sha256": source_hash_before,
            "source_size": [int(rgb.shape[1]), int(rgb.shape[0])],
            "scenario": scenario,
            "category": category,
            "detection_method": method["name"],
            "detected_count": len(components),
            "background_fit": fit_evidence,
        }
        manifest["sources"].append(source_record)

        destination = OUTPUT_ROOT / scenario / category
        destination.mkdir(parents=True, exist_ok=True)
        sheet_method = method
        if scenario not in method["exterior_pale_speckle_removal"]["scenarios"]:
            sheet_method = {
                **method,
                "exterior_pale_speckle_removal": {
                    **method["exterior_pale_speckle_removal"],
                    "enabled": False,
                },
            }
        if (
            scenario not in method["exterior_edge_feather"]["scenarios"]
            or category not in method["exterior_edge_feather"]["categories"]
        ):
            sheet_method = {
                **sheet_method,
                "exterior_edge_feather": {
                    **method["exterior_edge_feather"],
                    "enabled": False,
                },
            }
        for index, component in enumerate(components, start=1):
            output = destination / f"item-{index:03d}.png"
            item, crop_box, evidence = extract_item(rgb, predicted, labels, component, sheet_method)
            item.save(output, format="PNG", optimize=False, compress_level=9)
            manifest["items"].append(
                {
                    "id": f"{scenario}.{category}.{index:03d}",
                    "scenario": scenario,
                    "category": category,
                    "semantic": f"{category}_{index:03d}",
                    "source": f"assets/{relative_source}",
                    "output": output.relative_to(PROJECT_ROOT).as_posix(),
                    "crop_box": list(crop_box),
                    "output_size": list(item.size),
                    "anchor_recommendation": [round(item.size[0] / 2), item.size[1]],
                    "output_sha256": sha256(output),
                    **evidence,
                }
            )
        if sha256(source) != source_hash_before:
            raise RuntimeError(f"Source changed during processing: {source}")

    for relative_source, scenario in BACKGROUNDS.items():
        source = ASSETS_ROOT / relative_source
        destination = OUTPUT_ROOT / scenario / "background" / "background.png"
        destination.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(source, destination)
        with Image.open(destination) as image:
            size = list(image.size)
        manifest["backgrounds"].append(
            {
                "id": f"{scenario}.background",
                "scenario": scenario,
                "source": f"assets/{relative_source}",
                "output": destination.relative_to(PROJECT_ROOT).as_posix(),
                "detection_method": "background_passthrough",
                "crop_box": [0, 0, size[0], size[1]],
                "output_size": size,
                "source_sha256": sha256(source),
                "output_sha256": sha256(destination),
            }
        )

    manifest["summary"] = {
        "sheet_count": len(SHEETS),
        "item_count": len(manifest["items"]),
        "background_count": len(manifest["backgrounds"]),
        "scenario_counts": {
            scenario: sum(1 for item in manifest["items"] if item["scenario"] == scenario)
            for scenario in ("main", "mine", "port")
        },
        "edge_residue": {
            phase: {
                "ring_pixels": sum(item[f"edge_residue_{phase}"]["ring_pixels"] for item in manifest["items"]),
                "near_white_distance_le_12_pixels": sum(
                    item[f"edge_residue_{phase}"]["near_white_distance_le_12_pixels"]
                    for item in manifest["items"]
                ),
            }
            for phase in ("before", "after")
        },
        "white_outline_removal": {
            "before_pixels": sum(item["white_outline_pixels_before"] for item in manifest["items"]),
            "after_pixels": sum(item["white_outline_pixels_after"] for item in manifest["items"]),
            "removed_pixels": sum(item["white_outline_pixels_removed"] for item in manifest["items"]),
        },
        "exterior_pale_speckles": {
            "before_pixels": sum(item["exterior_pale_speckles"]["before_pixels"] for item in manifest["items"]),
            "after_pixels": sum(item["exterior_pale_speckles"]["after_pixels"] for item in manifest["items"]),
        },
        "exterior_edge_feathered_pixels": sum(item["exterior_edge_feathered_pixels"] for item in manifest["items"]),
    }
    for phase in ("before", "after"):
        residue = manifest["summary"]["edge_residue"][phase]
        residue["ratio"] = round(
            residue["near_white_distance_le_12_pixels"] / max(residue["ring_pixels"], 1),
            8,
        )
    manifest_path = OUTPUT_ROOT / "manifest.json"
    manifest_path.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    return manifest


def verify(manifest: dict) -> None:
    method = manifest["method"]
    for item in manifest["items"]:
        output = PROJECT_ROOT / item["output"]
        with Image.open(output) as image:
            if image.mode != "RGBA":
                raise RuntimeError(f"Expected RGBA output: {output}")
            rgba = np.asarray(image.convert("RGBA"))
        alpha = rgba[:, :, 3]
        if list(image.size) != item["output_size"]:
            raise RuntimeError(f"Size mismatch: {output}")
        if sha256(output) != item["output_sha256"]:
            raise RuntimeError(f"Hash mismatch: {output}")
        if not np.any(alpha) or not np.any(alpha == 255) or not np.any(alpha == 0):
            raise RuntimeError(f"Invalid alpha coverage: {output}")
        if np.any(rgba[alpha == 0, :3]):
            raise RuntimeError(f"Transparent RGB residue: {output}")
        ys, xs = np.nonzero(alpha >= method["alpha_visibility_threshold"])
        alpha_bbox = [int(xs.min()), int(ys.min()), int(xs.max() + 1), int(ys.max() + 1)]
        if alpha_bbox != item["alpha_bbox"]:
            raise RuntimeError(f"Alpha bbox mismatch: {output}")
    for background in manifest["backgrounds"]:
        if background["source_sha256"] != background["output_sha256"]:
            raise RuntimeError(f"Background passthrough mismatch: {background['output']}")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--verify", action="store_true", help="run pixel-level output verification")
    parser.add_argument(
        "--edge-contract",
        type=int,
        default=METHOD_BASE["edge_contract_pixels"],
        help="contract the exterior alpha matte by this many pixels (default: 1)",
    )
    parser.add_argument(
        "--soft-matte",
        type=float,
        default=METHOD_BASE["soft_matte_sigma"],
        help="Gaussian sigma used to soften the matte before contraction (default: 0.45)",
    )
    args = parser.parse_args()
    if args.edge_contract < 0:
        parser.error("--edge-contract must be >= 0")
    if args.soft_matte < 0:
        parser.error("--soft-matte must be >= 0")
    method = {
        **METHOD_BASE,
        "edge_contract_pixels": args.edge_contract,
        "soft_matte_sigma": args.soft_matte,
    }
    manifest = build(method)
    if args.verify:
        verify(manifest)
    print(json.dumps(manifest["summary"], ensure_ascii=False))


if __name__ == "__main__":
    main()
