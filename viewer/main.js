/**
 * Name:		pseudoxd-viewer
 * Version:		v1.0
 * Author:		t7ru [[User:Gabonnie]]
 * Description:	Allow pseudoxd's spritesheets to be panned.
 */
(() => {
	const FRAME_AMOUNT = 24;
	const COLS = 5;
	const ROWS = 5;

	const setFrame = (viewport, sprite, frame) => {
		frame = ((frame % FRAME_AMOUNT) + FRAME_AMOUNT) % FRAME_AMOUNT;
		viewport._currentFrame = frame;
		const col = frame % COLS;
		const row = Math.floor(frame / COLS);
		sprite.style.transform = `translate(-${(col / COLS) * 100}%, -${(row / ROWS) * 100}%)`;
	};

	document.querySelectorAll(".pseudo-3d-viewport").forEach((viewport) => {
		const sprite = viewport.querySelector("img");
		if (!sprite) return;

		const startFrame = parseInt(viewport.dataset.frameStart, 10) || 0;
		viewport._frameAmount = FRAME_AMOUNT;
		setFrame(viewport, sprite, startFrame);
	});

	const drag = (e, touch) => {
		const viewport = e.target.closest(".pseudo-3d-viewport");
		const sprite = viewport ? viewport.querySelector("img") : null;
		if (!sprite) return;
		e.preventDefault();

		const startX = touch ? e.touches[0].pageX : e.pageX;
		const startFrame = viewport._currentFrame || 0;
		const piItem = window.PseudoSkybox
			? viewport.closest(".pi-item")
			: null;
		const currentBgX = parseFloat(
			(piItem && piItem.style.backgroundPositionX) || 50,
		);

		const move = (ev) => {
			const x = touch ? ev.touches[0].pageX : ev.pageX;
			const delta = x - startX;
			let frame =
				(startFrame - Math.floor(delta / (window.PseudoSpeed || 10))) %
				FRAME_AMOUNT;
			if (frame < 0) frame += FRAME_AMOUNT;
			setFrame(viewport, sprite, frame);

			if (piItem) {
				const newBgX = Math.min(
					100,
					Math.max(
						0,
						currentBgX - delta * (window.PseudoSkyboxSpeed || 0.01),
					),
				);
				piItem.style.backgroundPositionX = `${newBgX}%`;
			}
		};

		const up = () => {
			document.removeEventListener(
				touch ? "touchmove" : "mousemove",
				move,
			);
			document.removeEventListener(touch ? "touchend" : "mouseup", up);
		};

		document.addEventListener(touch ? "touchmove" : "mousemove", move);
		document.addEventListener(touch ? "touchend" : "mouseup", up);
	};

	document.addEventListener("mousedown", drag);
	document.addEventListener("touchstart", (e) => drag(e, 1));
})();
